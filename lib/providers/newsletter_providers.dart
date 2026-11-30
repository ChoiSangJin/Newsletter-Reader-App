import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/article_database.dart';
import '../data/mail_account.dart';
import '../data/naver_imap_service.dart';
import '../data/newsletter_repository.dart';

final newsletterRepositoryProvider = Provider<NewsletterRepository>(
  (ref) => NewsletterRepository(
    ArticleDatabase(),
    const MailAccountStore(),
    const NaverImapService(),
  ),
);
