import 'dart:convert';

import 'package:cp949_codec/cp949_codec.dart';
import 'package:enough_mail/enough_mail.dart';

import 'article.dart';

class NewsletterMime {
  const NewsletterMime();

  static const _koreanCharsets = {
    'euc-kr', 'euckr', 'ks_c_5601-1987', 'ksc5601', 'cp949', 'windows-949',
  };
  static final _encodedWord = RegExp(r'=\?([^?\s]+)\?([bBqQ])\?([^?]*)\?=');
  static final _encodedWordGap = RegExp(r'\?=[ \t\r\n]+(?==\?)');
  static final _imapDate = RegExp(r'^(\d{1,2})-([a-zA-Z]{3})-(\d{4}) ');

  Article article(MimeMessage message, int uid, String mailbox) {
    final from = _recover(() =>
        message.from?.firstOrNull ?? message.envelope?.from?.firstOrNull);
    final email = from?.email.trim() ?? '';
    final sender = _header(from?.personalName)?.trim();
    final subject = _header(_recover(() => message.getHeaderValue('subject')));
    final html = _recover(() => _part(message, MediaSubtype.textHtml));
    final plain = html == null
        ? _recover(() => _part(message, MediaSubtype.textPlain))
        : null;
    final escaped = const HtmlEscape().convert(plain ?? '본문을 읽을 수 없습니다.');
    return Article(
      uid: uid,
      mailbox: mailbox,
      senderName: sender?.isNotEmpty == true
          ? sender!
          : (email.isEmpty ? '알 수 없는 발신자' : email),
      senderEmail: email,
      subject: subject?.trim().isNotEmpty == true ? subject! : '(제목 없음)',
      receivedAt: _receivedAt(message),
      htmlBody: html ?? '<pre style="white-space:pre-wrap;overflow-wrap:anywhere">'
          '$escaped</pre>',
      isRead: message.isSeen,
    );
  }

  DateTime _receivedAt(MimeMessage message) {
    final internal = message.internalDate?.trim();
    final receivedAt = _recover(
      () => DateCodec.decodeDate(internal?.replaceFirstMapped(
        _imapDate, (match) => '${match[1]} ${match[2]} ${match[3]} ',
      )),
    );
    return receivedAt ??
        _recover(message.decodeDate) ??
        DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
  }

  String? _header(String? value) => value
      ?.replaceAll(_encodedWordGap, '?=')
      .replaceAllMapped(_encodedWord, (word) {
        final original = word[0]!;
        if (!_koreanCharsets.contains(word[1]!.toLowerCase())) {
          return _recover(() => MailCodec.decodeHeader(original)) ?? original;
        }
        return _recover(() {
          final payload = word[3]!;
          final bytes = word[2]!.toLowerCase() == 'b'
              ? base64.decode(payload)
              : MailCodec.quotedPrintable.decodeData(payload.replaceAll('_', ' '));
          return _decodeKorean(bytes);
        }) ?? original;
      });

  String? _part(MimePart part, MediaSubtype subtype) {
    if (part.mediaType.isMessage ||
        part.getHeaderContentDisposition()?.disposition == ContentDisposition.attachment) {
      return null;
    }
    if (part.mediaType.sub == subtype) {
      final encoding = part.getHeaderContentType()?.parameters['charset']
          ?.trim().toLowerCase();
      final decoded = _recover(() {
        if (_koreanCharsets.contains(encoding)) {
          final bytes = part.decodeContentBinary();
          return bytes == null ? null : _decodeKorean(bytes);
        }
        return part.decodeContentText();
      });
      if (decoded?.isNotEmpty == true) return decoded;
      final bytes = _recover(part.decodeContentBinary);
      if (bytes != null && bytes.isNotEmpty) {
        return _recover(() => utf8.decode(bytes)) ??
            _recover(() => cp949.decode(bytes)) ??
            utf8.decode(bytes, allowMalformed: true);
      }
    }
    for (final child in part.parts ?? const <MimePart>[]) {
      final text = _recover(() => _part(child, subtype));
      if (text != null) return text;
    }
    return null;
  }

  String _decodeKorean(List<int> bytes) =>
      _recover(() => cp949.decode(bytes)) ??
      _recover(() => utf8.decode(bytes)) ??
      cp949.decode(bytes, allowInvalid: true);

  // A malformed part or header should not discard the rest of the message.
  T? _recover<T>(T? Function() read) {
    try {
      return read();
    } on Exception {
      return null;
    } on ArgumentError {
      return null;
    } on StateError {
      return null;
    }
  }
}
