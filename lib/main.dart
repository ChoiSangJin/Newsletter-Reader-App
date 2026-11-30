import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'core/app_identity.dart';

void main() => runApp(const ProviderScope(child: NewsletterReaderApp()));

class NewsletterReaderApp extends StatelessWidget {
  const NewsletterReaderApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: appName,
      theme: ThemeData(useMaterial3: true),
      home: const Scaffold(body: Center(child: Text(appName))),
    );
  }
}
