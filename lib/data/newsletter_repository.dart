import 'article.dart';
import 'article_database.dart';
import 'mail_account.dart';
import 'naver_imap_service.dart';

class NewsletterRepository {
  NewsletterRepository(this._db, this._accounts, this._imap);

  final ArticleDatabase _db;
  final MailAccountStore _accounts;
  final NaverImapService _imap;
  Future<void> _pending = Future.value();

  Future<T> _serialize<T>(Future<T> Function() action) {
    final result = _pending.then((_) => action());
    _pending = result.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return result;
  }

  Future<List<String>> testConnection(MailCredentials credentials) =>
      _imap.listMailboxes(credentials);

  Future<List<Article>> previewMailbox(MailCredentials credentials, String mailbox) =>
      _imap.withMailbox(credentials, mailbox, (session) => session.preview());

  Future<String?> selectedMailbox() => _serialize(() async {
    final account = await _accounts.read();
    if (account == null) return null;
    return _db.selectedMailbox(account.id);
  });

  Future<void> configure(MailCredentials credentials, String mailbox) =>
      _serialize(() async {
        await _imap.withMailbox(credentials, mailbox, (_) async {});
        final account = await _accounts.save(credentials);
        await _db.selectMailbox(account.id, mailbox);
      });

  Future<List<String>> mailboxes() => _serialize(() async {
    final account = await _requireAccount();
    return _imap.listMailboxes(account.credentials);
  });

  Future<void> changeMailbox(String mailbox) => _serialize(() async {
    final account = await _requireAccount();
    await _imap.withMailbox(account.credentials, mailbox, (_) async {});
    await _db.selectMailbox(account.id, mailbox);
  });

  Future<int> synchronize() => _serialize(() async {
    final account = await _requireAccount();
    final mailbox = await _db.selectedMailbox(account.id);
    if (mailbox == null) throw const MailFailure(MailFailureKind.mailbox);
    return _imap.withMailbox(account.credentials, mailbox, (session) async {
      final lastUid = await _db.latestUid(session.uidValidity);
      var count = 0;
      await for (final articles in session.fetchAfter(lastUid)) {
        await _db.saveArticles(session.uidValidity, articles);
        count += articles.length;
      }
      // Record a new UIDVALIDITY even if its mailbox is empty.
      await _db.saveArticles(session.uidValidity, const []);
      await _db.recordSync(DateTime.now());
      return count;
    });
  });

  Future<List<Article>> articles({
    ArticleFilter filter = ArticleFilter.all,
    String? senderEmail,
  }) => _db.list(filter: filter, senderEmail: senderEmail);

  Future<Article?> article(int uid) => _db.article(uid);
  Future<DateTime?> lastSync() => _db.lastSync();
  Future<int> readingPosition(Article article) => _db.readingPosition(article);
  Future<void> saveReadingPosition(Article article, int offset) =>
      _db.saveReadingPosition(article, offset);
  Future<List<SubscriptionSummary>> subscriptions() => _db.subscriptions();
  Future<void> markRead(Article article) => _db.markRead(article);
  Future<void> toggleBookmark(Article article) =>
      _serialize(() => _db.toggleBookmark(article));
  Future<void> clearCache() => _serialize(_db.clearCache);

  Future<void> logout() => _serialize(() async {
    await _accounts.clear();
    await _db.clearAccount();
  });

  Future<StoredMailAccount> _requireAccount() async {
    final account = await _accounts.read();
    if (account == null) {
      throw const MailFailure(MailFailureKind.invalidCredentials);
    }
    return account;
  }
}
