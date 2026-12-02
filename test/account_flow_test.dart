import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:newsletter_reader/data/article.dart';
import 'package:newsletter_reader/data/mail_account.dart';
import 'package:newsletter_reader/data/newsletter_repository.dart';
import 'package:newsletter_reader/main.dart';
import 'package:newsletter_reader/providers/newsletter_providers.dart';

void main() {
  testWidgets('connects a selected mailbox and refreshes the newsletter feed', (tester) async {
    await tester.binding.setSurfaceSize(const Size(500, 950));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final repository = _Repository();
    await tester.pumpWidget(ProviderScope(
      overrides: [newsletterRepositoryProvider.overrideWithValue(repository)],
      child: const NewsletterReaderApp(),
    ));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextFormField).at(0), 'reader@naver.com');
    await tester.enterText(find.byType(TextFormField).at(1), 'example password');
    await tester.tap(find.text('연결 테스트 및 메일함 불러오기'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('뉴스레터').last);
    await tester.pumpAndSettle();
    expect(find.text('최근 메일 미리보기'), findsOneWidget);
    expect(find.text('미리보기 기사'), findsOneWidget);
    await tester.ensureVisible(find.text('이 메일함으로 시작'));
    await tester.tap(find.text('이 메일함으로 시작'));
    await tester.pumpAndSettle();

    expect(repository.mailbox, '뉴스레터');
    expect(repository.syncCount, 1);
    expect(find.text('오늘의 기사'), findsOneWidget);
    expect(find.textContaining('새 글 1개'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '없는 기사');
    await tester.pumpAndSettle();
    expect(find.text('검색 조건에 맞는 글이 없습니다.'), findsOneWidget);
    await tester.tap(find.text('필터 초기화'));
    await tester.pumpAndSettle();
    expect(find.text('오늘의 기사'), findsOneWidget);
    await tester.tap(find.text('북마크'));
    await tester.pumpAndSettle();
    expect(find.text('북마크한 글이 없습니다.'), findsOneWidget);
  });
}

class _Repository implements NewsletterRepository {
  String? mailbox;
  int syncCount = 0;

  @override
  Future<String?> selectedMailbox() async => mailbox;

  @override
  Future<List<String>> testConnection(MailCredentials credentials) async {
    expect(credentials.email, 'reader@naver.com');
    expect(credentials.appPassword, 'examplepassword');
    return ['받은메일함', '뉴스레터'];
  }

  @override
  Future<void> configure(MailCredentials credentials, String mailbox) async {
    this.mailbox = mailbox;
  }

  @override
  Future<List<Article>> previewMailbox(MailCredentials credentials, String mailbox) async => [
    Article(
      uid: 1,
      mailbox: mailbox,
      senderName: '편집부',
      senderEmail: 'editor@example.com',
      subject: '미리보기 기사',
      receivedAt: DateTime.utc(2026, 11, 30),
      htmlBody: '',
      isRead: false,
    ),
  ];

  @override
  Future<int> synchronize() async => ++syncCount;

  @override
  Future<DateTime?> lastSync() async => syncCount == 0 ? null : DateTime.utc(2026, 11, 30);

  @override
  Future<List<Article>> articles({
    ArticleFilter filter = ArticleFilter.all,
    String? senderEmail,
  }) async => [
    if (syncCount > 0)
      Article(
        uid: 1,
        mailbox: '뉴스레터',
        senderName: '편집부',
        senderEmail: 'editor@example.com',
        subject: '오늘의 기사',
        receivedAt: DateTime.utc(2026, 11, 30),
        htmlBody: '<p>본문</p>',
        isRead: false,
      ),
  ];

  @override
  Future<List<SubscriptionSummary>> subscriptions() async => [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
