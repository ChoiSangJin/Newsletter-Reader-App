import 'package:enough_mail/enough_mail.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:newsletter_reader/data/newsletter_mime.dart';

void main() {
  const mime = NewsletterMime();

  test('decodes Korean headers and EUC-KR quoted-printable HTML', () {
    final message = MimeMessage.parseFromText([
      'From: =?EUC-KR?Q?=C7=D1=B1=DB?= <sender@example.com>',
      'Subject: =?EUC-KR?B?x9Gx2w==?=',
      'MIME-Version: 1.0',
      'Content-Type: text/html; charset=EUC-KR',
      'Content-Transfer-Encoding: quoted-printable',
      '',
      '<p>=C7=D1=B1=DB</p>',
    ].join('\r\n'))..internalDate = '30-Nov-2026 09:00:00 +0900';

    final article = mime.article(message, 42, '뉴스레터');
    expect(article.senderName, '한글');
    expect(article.senderEmail, 'sender@example.com');
    expect(article.subject, '한글');
    expect(article.htmlBody, contains('<p>한글</p>'));
    expect(article.receivedAt.toUtc(), DateTime.utc(2026, 11, 30));
  });

  test('escapes base64 UTF-8 plain text before rendering as HTML', () {
    final message = MimeMessage.parseFromText([
      'Subject: =?UTF-8?B?7ZWc6riA?=',
      'Content-Type: text/plain; charset=utf-8',
      'Content-Transfer-Encoding: base64',
      '',
      'PO2VnOq4gD4=',
    ].join('\r\n'));

    final article = mime.article(message, 43, '뉴스레터');
    expect(article.subject, '한글');
    expect(article.htmlBody, contains('&lt;한글&gt;'));
  });
}
