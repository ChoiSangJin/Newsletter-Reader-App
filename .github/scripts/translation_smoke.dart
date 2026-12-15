import 'package:flutter/widgets.dart';
import 'package:newsletter_reader/core/reader_translation.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    final article = await translateNewsletter(
      'Hello, how are you?',
      '<p>This is a test of newsletter translation.</p>',
    );
    final korean = RegExp(r'[가-힣]');
    if (!korean.hasMatch(article.subject) || !korean.hasMatch(article.body)) {
      throw StateError('Expected Korean in both the subject and the body');
    }
    debugPrint('TRANSLATION_SMOKE_PASS');
  } catch (error) {
    debugPrint('TRANSLATION_SMOKE_FAIL $error');
  }
}
