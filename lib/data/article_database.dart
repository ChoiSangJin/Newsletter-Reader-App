import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';

import 'article.dart';

class ArticleDatabase {
  late final Future<Database> _database = _open();

  Future<Database> _open() async => openDatabase(
    path.join(await getDatabasesPath(), 'pyeonjisup.db'),
    version: 1,
    onCreate: (db, _) async {
      await db.execute('''
        CREATE TABLE articles (
          uid INTEGER PRIMARY KEY,
          mailbox TEXT NOT NULL,
          sender_name TEXT NOT NULL,
          sender_email TEXT NOT NULL COLLATE NOCASE,
          subject TEXT NOT NULL,
          received_at INTEGER NOT NULL,
          html_body TEXT NOT NULL,
          is_read INTEGER NOT NULL DEFAULT 0 CHECK (is_read IN (0, 1)),
          is_bookmarked INTEGER NOT NULL DEFAULT 0 CHECK (is_bookmarked IN (0, 1))
        )
      ''');
      await db.execute('''
        CREATE TABLE settings (key TEXT PRIMARY KEY, value TEXT NOT NULL)
      ''');
      await db.execute('''
        CREATE INDEX articles_by_sender_date
        ON articles (sender_email, received_at DESC, uid DESC)
      ''');
    },
  );

  Future<String?> _setting(DatabaseExecutor db, String key) async {
    final rows = await db.query(
      'settings',
      columns: ['value'],
      where: 'key = ?',
      whereArgs: [key],
    );
    return rows.firstOrNull?['value'] as String?;
  }

  Future<void> _writeSetting(
    DatabaseExecutor db,
    String key,
    String value,
  ) async {
    await db.insert('settings', {
      'key': key,
      'value': value,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<String?> selectedMailbox(String account) async {
    final db = await _database;
    return db.transaction((tx) async {
      if (await _setting(tx, 'account') != account) return null;
      return _setting(tx, 'mailbox');
    });
  }

  Future<void> selectMailbox(String account, String mailbox) async {
    final db = await _database;
    await db.transaction((tx) async {
      if (await _setting(tx, 'account') == account &&
          await _setting(tx, 'mailbox') == mailbox) {
        return;
      }
      await _clearCache(tx);
      await _writeSetting(tx, 'account', account);
      await _writeSetting(tx, 'mailbox', mailbox);
    });
  }

  // UIDs are only unique in one mailbox and one UIDVALIDITY epoch.
  Future<int?> latestUid(int uidValidity) async {
    final db = await _database;
    return db.transaction((tx) async {
      if (await _setting(tx, 'uid_validity') != uidValidity.toString()) {
        return null;
      }
      final rows = await tx.rawQuery('SELECT MAX(uid) FROM articles');
      return Sqflite.firstIntValue(rows);
    });
  }

  Future<void> saveArticles(int uidValidity, Iterable<Article> articles) async {
    final db = await _database;
    await db.transaction((tx) async {
      if (await _setting(tx, 'uid_validity') != uidValidity.toString()) {
        await _clearCache(tx);
        await _writeSetting(tx, 'uid_validity', uidValidity.toString());
      }
      final batch = tx.batch();
      for (final article in articles) {
        batch.insert(
          'articles',
          article.toRow(),
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );
      }
      await batch.commit(noResult: true);
    });
  }

  Future<List<Article>> list({
    ArticleFilter filter = ArticleFilter.all,
    String? senderEmail,
  }) async {
    final db = await _database;
    final filterClause = switch (filter) {
      ArticleFilter.all => null,
      ArticleFilter.unread => 'is_read = 0',
      ArticleFilter.bookmarked => 'is_bookmarked = 1',
    };
    final clauses = [
      ?filterClause,
      if (senderEmail != null) 'sender_email = ?',
    ];
    final rows = await db.query(
      'articles',
      columns: [
        'uid', 'mailbox', 'sender_name', 'sender_email', 'subject',
        'received_at', 'is_read', 'is_bookmarked',
      ],
      where: clauses.isEmpty ? null : clauses.join(' AND '),
      whereArgs: senderEmail == null ? null : [senderEmail],
      orderBy: 'received_at DESC, uid DESC',
    );
    return rows.map(Article.fromRow).toList(growable: false);
  }

  Future<Article?> article(int uid) async {
    final db = await _database;
    final rows = await db.query(
      'articles', where: 'uid = ?', whereArgs: [uid],
    );
    final row = rows.firstOrNull;
    return row == null ? null : Article.fromRow(row);
  }

  Future<DateTime?> lastSync() async {
    final value = await _setting(await _database, 'last_sync');
    return value == null ? null : DateTime.tryParse(value)?.toLocal();
  }

  Future<void> recordSync(DateTime time) async =>
      _writeSetting(await _database, 'last_sync', time.toUtc().toIso8601String());

  String _positionKey(Article article) =>
      'reading_position:${article.uid}:${article.receivedAt.millisecondsSinceEpoch}';

  Future<int> readingPosition(Article article) async =>
      int.tryParse(await _setting(await _database, _positionKey(article)) ?? '') ?? 0;

  Future<void> saveReadingPosition(Article article, int offset) async {
    final db = await _database;
    await db.transaction((tx) async {
      final rows = await tx.query(
        'articles',
        columns: ['uid'],
        where: 'uid = ? AND mailbox = ? AND received_at = ? AND subject = ?',
        whereArgs: [article.uid, article.mailbox, article.receivedAt.millisecondsSinceEpoch, article.subject],
      );
      if (rows.isNotEmpty) {
        await _writeSetting(tx, _positionKey(article), offset.toString());
      }
    });
  }

  Future<List<SubscriptionSummary>> subscriptions() async {
    final db = await _database;
    final rows = await db.rawQuery('''
      WITH grouped AS (
        SELECT sender_email, COUNT(*) AS total,
               SUM(1 - is_read) AS unread, MAX(uid) AS latest_uid
        FROM articles GROUP BY sender_email
      )
      SELECT a.sender_email, a.sender_name, grouped.total, grouped.unread
      FROM grouped JOIN articles a ON a.uid = grouped.latest_uid
      ORDER BY a.sender_name COLLATE NOCASE, a.sender_email
    ''');
    return [
      for (final row in rows)
        SubscriptionSummary(
          row['sender_email'] as String,
          row['sender_name'] as String,
          row['total'] as int,
          row['unread'] as int,
        ),
    ];
  }

  Future<void> markRead(Article article) async {
    final db = await _database;
    await db.update(
      'articles', {'is_read': 1},
      where: 'uid = ? AND mailbox = ? AND received_at = ? AND subject = ?',
      whereArgs: [article.uid, article.mailbox, article.receivedAt.millisecondsSinceEpoch, article.subject],
    );
  }

  Future<void> toggleBookmark(Article article) async {
    final db = await _database;
    await db.rawUpdate(
      'UPDATE articles SET is_bookmarked = 1 - is_bookmarked '
      'WHERE uid = ? AND mailbox = ?',
      [article.uid, article.mailbox],
    );
  }

  Future<void> _clearCache(DatabaseExecutor db) async {
    await db.delete('articles');
    await db.delete(
      'settings',
      where: "key IN (?, ?) OR key GLOB 'reading_position:*'",
      whereArgs: ['uid_validity', 'last_sync'],
    );
  }

  Future<void> clearCache() async {
    final db = await _database;
    await db.transaction(_clearCache);
  }

  Future<void> clearAccount() async {
    final db = await _database;
    await db.transaction((tx) async {
      await tx.delete('articles');
      await tx.delete('settings');
    });
  }
}
