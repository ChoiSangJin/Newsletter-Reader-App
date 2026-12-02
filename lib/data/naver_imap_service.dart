import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:enough_mail/enough_mail.dart';

import 'article.dart';
import 'mail_account.dart';
import 'newsletter_mime.dart';

enum MailFailureKind { invalidCredentials, authentication, network, mailboxList, mailbox, protocol }

class MailFailure implements Exception {
  const MailFailure(this.kind);

  final MailFailureKind kind;

  String get message => switch (kind) {
    MailFailureKind.invalidCredentials => '네이버 이메일 주소와 애플리케이션 비밀번호를 입력하세요.',
    MailFailureKind.authentication => '네이버가 로그인을 거절했습니다. 입력한 계정에서 발급한 앱 비밀번호를 확인하세요.',
    MailFailureKind.network => '네이버 메일에 연결할 수 없습니다. 네트워크를 확인하고 다시 시도하세요.',
    MailFailureKind.mailbox => '선택한 메일함을 열 수 없습니다. 메일함을 다시 선택하세요.',
    MailFailureKind.mailboxList => '로그인은 성공했지만 메일함 목록을 가져오지 못했습니다. 다시 시도해 주세요.',
    MailFailureKind.protocol => '네이버 메일의 응답을 처리할 수 없습니다. 잠시 후 다시 시도하세요.',
  };

  @override
  String toString() => message;
}

class NaverImapService {
  const NaverImapService();

  static const _timeout = Duration(seconds: 25);

  Future<List<String>> listMailboxes(MailCredentials credentials) =>
      _session(credentials, (client) async {
        final boxes = await _mailboxes(client);
        return [for (final box in boxes) box.path];
      });

  Future<T> withMailbox<T>(
    MailCredentials credentials,
    String path,
    Future<T> Function(NaverMailboxSession) action,
  ) => _session(credentials, (client) async {
    final boxes = await _mailboxes(client);
    final box = boxes.where((box) => box.path == path).firstOrNull;
    if (box == null) throw const MailFailure(MailFailureKind.mailbox);
    final selected = await client.examineMailbox(box);
    final uidValidity = selected.uidValidity;
    if (uidValidity == null || uidValidity <= 0) {
      throw const MailFailure(MailFailureKind.protocol);
    }
    return action(NaverMailboxSession._(client, selected, uidValidity));
  });

  Future<List<Mailbox>> _mailboxes(ImapClient client) async {
    try {
      return [
        for (final box in await client.listMailboxes(recursive: true))
          if (!box.isNotSelectable) box,
      ];
    } on ImapException {
      if (!client.isConnected) rethrow;
      throw const MailFailure(MailFailureKind.mailboxList);
    }
  }

  Future<T> _session<T>(
    MailCredentials credentials,
    Future<T> Function(ImapClient) action,
  ) async {
    if (!credentials.isValid) {
      throw const MailFailure(MailFailureKind.invalidCredentials);
    }
    final client = ImapClient(
      defaultWriteTimeout: _timeout,
      defaultResponseTimeout: _timeout,
    );
    try {
      await client.connectToServer(
        'imap.naver.com', 993, isSecure: true, timeout: _timeout,
      );
      try {
        await client.login(credentials.email, credentials.appPassword);
      } on ImapException catch (error) {
        if (client.isConnected &&
            !(error.message?.toLowerCase().contains('timeout') ?? false)) {
          throw const MailFailure(MailFailureKind.authentication);
        }
        throw const MailFailure(MailFailureKind.network);
      }
      return await action(client);
    } on SocketException {
      throw const MailFailure(MailFailureKind.network);
    } on TlsException {
      throw const MailFailure(MailFailureKind.network);
    } on TimeoutException {
      throw const MailFailure(MailFailureKind.network);
    } on ImapException {
      throw MailFailure(
        client.isConnected ? MailFailureKind.protocol : MailFailureKind.network,
      );
    } finally {
      try {
        await client.disconnect().timeout(_timeout);
      } on Exception {
        // The request result is independent of errors during socket cleanup.
      }
    }
  }
}

class NaverMailboxSession {
  NaverMailboxSession._(this._client, this._mailbox, this.uidValidity);

  static const _batchSize = 30;
  static const _fetch = '(UID FLAGS INTERNALDATE BODY.PEEK[])';
  static const _decoder = NewsletterMime();

  final ImapClient _client;
  final Mailbox _mailbox;
  final int uidValidity;

  Future<List<Article>> preview() async {
    final total = _mailbox.messagesExists;
    if (total == 0) return [];
    final result = await _client.fetchMessages(
      MessageSequence.fromRange(max(1, total - 4), total),
      '(UID INTERNALDATE ENVELOPE)',
    );
    return _articles(result)..sort((a, b) => b.uid.compareTo(a.uid));
  }

  Stream<List<Article>> fetchAfter(int? lastUid) async* {
    final total = _mailbox.messagesExists;
    if (total == 0) return;
    if (lastUid == null) {
      final result = await _client.fetchMessages(
        MessageSequence.fromRange(max(1, total - _batchSize + 1), total),
        _fetch,
      );
      yield _articles(result);
      return;
    }

    final upper = _mailbox.uidNext;
    if (upper != null && upper <= lastUid + 1) return;
    final end = upper == null ? '*' : '${upper - 1}';
    final search = await _client.uidSearchMessages(
      searchCriteria: 'UID ${lastUid + 1}:$end',
    );
    // A range ending in "*" can also match the previous highest UID.
    final uids = (search.matchingSequence?.toList() ?? <int>[])
        .where((uid) => uid > lastUid)
        .toSet()
        .toList()..sort();
    for (var start = 0; start < uids.length; start += _batchSize) {
      final ids = uids.sublist(start, min(start + _batchSize, uids.length));
      final result = await _client.uidFetchMessages(
        MessageSequence.fromIds(ids, isUid: true),
        _fetch,
      );
      yield _articles(result, requested: ids.toSet());
    }
  }

  List<Article> _articles(FetchImapResult result, {Set<int>? requested}) {
    final articles = <Article>[];
    for (final message in result.messages) {
      final uid = message.uid;
      if (uid == null || uid <= 0) {
        throw const MailFailure(MailFailureKind.protocol);
      }
      if (requested == null || requested.contains(uid)) {
        articles.add(_decoder.article(message, uid, _mailbox.path));
      }
    }
    return articles;
  }
}
