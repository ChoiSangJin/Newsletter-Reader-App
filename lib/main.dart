import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'core/app_identity.dart';
import 'core/reader_theme.dart';
import 'providers/newsletter_providers.dart';
import 'screens/account_screen.dart';
import 'screens/library_screen.dart';

void main() => runApp(const ProviderScope(child: NewsletterReaderApp()));

class NewsletterReaderApp extends StatelessWidget {
  const NewsletterReaderApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: appName,
      theme: readerTheme(),
      debugShowCheckedModeBanner: false,
      home: const _AccountGate(),
    );
  }
}

class _AccountGate extends ConsumerStatefulWidget {
  const _AccountGate();

  @override
  ConsumerState<_AccountGate> createState() => _AccountGateState();
}

class _AccountGateState extends ConsumerState<_AccountGate> {
  late Future<String?> _mailbox;

  @override
  void initState() {
    super.initState();
    _mailbox = ref.read(newsletterRepositoryProvider).selectedMailbox();
  }

  @override
  Widget build(BuildContext context) {
    final repository = ref.watch(newsletterRepositoryProvider);
    return FutureBuilder<String?>(
      future: _mailbox,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }
        if (snapshot.hasError) {
          return Scaffold(
            body: Center(
              child: FilledButton(
                onPressed: () => setState(() {
                  _mailbox = repository.selectedMailbox();
                }),
                child: const Text('계정 정보 다시 불러오기'),
              ),
            ),
          );
        }
        final mailbox = snapshot.data;
        return mailbox == null
            ? AccountScreen(
                repository: repository,
                onConnected: (box) => setState(() {
                  _mailbox = Future.value(box);
                }),
              )
            : LibraryScreen(
                repository: repository,
                mailbox: mailbox,
                onLogout: () => setState(() {
                  _mailbox = Future.value();
                }),
              );
      },
    );
  }
}
