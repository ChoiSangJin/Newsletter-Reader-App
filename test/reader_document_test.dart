import 'package:flutter_test/flutter_test.dart';
import 'package:html/parser.dart';
import 'package:newsletter_reader/core/reader_document.dart';

void main() {
  test('preserves newsletter text and blocks active email content', () {
    final rendered = parse(readerDocument('''
<html><head><meta name="viewport" content="width=1200">
<meta http-equiv="refresh" content="0;url=https://tracker.example">
<script>alert(1)</script><style>table { color: green; }</style></head>
<body><table><tr><td>편지 기사</td></tr></table>
<iframe src="https://tracker.example"></iframe>
<a href="https://example.com/article" target="_blank" ping="https://tracker.example">읽기</a>
<a href="javascript:alert(1)" onclick="alert(1)">차단</a></body></html>
'''));
    expect(rendered.body!.text, contains('편지 기사'));
    expect(rendered.querySelectorAll('script, iframe, [target], [ping], [onclick]'), isEmpty);
    expect(rendered.querySelector('meta[name=viewport]')!.attributes['content'], contains('device-width'));
    expect(rendered.querySelector('meta[http-equiv=Content-Security-Policy]')!.attributes['content'], contains('img-src data:'));
    final links = rendered.querySelectorAll('a');
    expect(links.first.attributes['href'], 'https://example.com/article');
    expect(links.last.attributes['href'], isNull);
  });

  test('external links require an HTTP(S) origin without user info', () {
    expect(externalArticleLink('https://example.com')?.host, 'example.com');
    for (final url in ['//example.com', 'file:///etc/passwd', 'intent://app', 'https://user@example.com']) {
      expect(externalArticleLink(url), isNull);
    }
  });
}
