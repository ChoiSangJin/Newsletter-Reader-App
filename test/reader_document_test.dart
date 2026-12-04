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

  test('preserves publisher table columns, widths and colors', () {
    const source = '''
<style>#data td { color: purple; }</style>
<body style="background: white">
<table id="outer" width="600">
  <colgroup><col><col><col></colgroup>
  <tr><td></td><td>
    <table id="data">
      <tr><td>S&amp;P 500</td><td>7,405.98</td>
        <td style="color: red">▲ +0.06%</td></tr>
    </table>
  </td><td></td></tr>
</table></body>''';
    final original = parse(readerDocument(source));
    final cells = original.querySelector('#data tr')!.children;
    expect(cells.map((cell) => cell.text), ['S&P 500', '7,405.98', '▲ +0.06%']);
    expect(cells.last.attributes['style'], 'color: red');
    expect(original.querySelector('#outer')!.attributes['width'], '600');
    expect(original.body!.attributes['style'], 'background: white');
    expect(original.head!.text, contains('#data td { color: purple; }'));
    expect(original.head!.text, isNot(contains('table-layout: fixed')));
    expect(original.querySelector('meta[http-equiv=Content-Security-Policy]')!
        .attributes['content'], contains('img-src data:;'));
  });

  test('opting in allows HTTPS images only for that document', () {
    const source = '''
<img src="//cdn.example/photo.jpg" onerror="alert(1)">
<script>alert(1)</script><iframe src="https://cdn.example/frame"></iframe>
''';
    final enabled = parse(readerDocument(source, showExternalImages: true));
    expect(enabled.querySelector('img')!.attributes['src'], 'https://cdn.example/photo.jpg');
    expect(enabled.querySelector('meta[name=referrer]')!.attributes['content'], 'no-referrer');
    expect(enabled.querySelectorAll('script, iframe, [onerror]'), isEmpty);
    final blocked = parse(readerDocument(source));
    expect(blocked.querySelector('img'), isNull);
    expect(blocked.querySelector('.reader-hidden-image')?.text, '외부 이미지 숨김');

    for (final (document, expected) in [
      (enabled, 'img-src data: https:'),
      (blocked, 'img-src data:'),
    ]) {
      final policy = document
          .querySelector('meta[http-equiv=Content-Security-Policy]')!
          .attributes['content']!;
      expect(policy.split(';').map((directive) => directive.trim()), contains(expected));
      expect(policy, contains("default-src 'none';"));
    }
  });
}
