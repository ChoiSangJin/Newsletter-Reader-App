enum ArticleFilter { all, unread, bookmarked }

class Article {
  const Article({
    required this.uid,
    required this.mailbox,
    required this.senderName,
    required this.senderEmail,
    required this.subject,
    required this.receivedAt,
    required this.htmlBody,
    required this.isRead,
    this.isBookmarked = false,
  });

  factory Article.fromRow(Map<String, Object?> row) => Article(
    uid: row['uid'] as int,
    mailbox: row['mailbox'] as String,
    senderName: row['sender_name'] as String,
    senderEmail: row['sender_email'] as String,
    subject: row['subject'] as String,
    receivedAt: DateTime.fromMillisecondsSinceEpoch(
      row['received_at'] as int,
      isUtc: true,
    ),
    htmlBody: row['html_body'] as String? ?? '',
    isRead: row['is_read'] == 1,
    isBookmarked: row['is_bookmarked'] == 1,
  );

  final int uid;
  final String mailbox;
  final String senderName;
  final String senderEmail;
  final String subject;
  final DateTime receivedAt;
  final String htmlBody;
  final bool isRead;
  final bool isBookmarked;

  Map<String, Object?> toRow() => {
    'uid': uid,
    'mailbox': mailbox,
    'sender_name': senderName,
    'sender_email': senderEmail,
    'subject': subject,
    'received_at': receivedAt.millisecondsSinceEpoch,
    'html_body': htmlBody,
    'is_read': isRead ? 1 : 0,
    'is_bookmarked': isBookmarked ? 1 : 0,
  };
}

class SubscriptionSummary {
  const SubscriptionSummary(this.email, this.name, this.total, this.unread);

  final String email;
  final String name;
  final int total;
  final int unread;
}
