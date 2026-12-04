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

  test('reading mode stacks email layout cells and preserves nested data tables', () {
    const source = '''
<table id="outer" width="600">
  <colgroup><col><col><col></colgroup>
  <tr><td></td><td><p>가운데 칸에 들어 있던 본문</p>
    <table id="data"><tr><th>항목</th><th>값</th></tr>
      <tr><td>뉴스레터</td><td>3개</td></tr>
    </table>
  </td><td></td></tr>
</table>''';
    final reader = parse(readerDocument(source));
    expect(reader.querySelector('#outer')!.attributes, contains('data-reader-layout'));
    expect(reader.querySelector('#data')!.attributes, isNot(contains('data-reader-layout')));
    expect(reader.querySelector('#outer p')!.text, '가운데 칸에 들어 있던 본문');
    expect(reader.head!.text, contains('display: block; box-sizing: border-box; width: 100%'));
    expect(reader.head!.text, isNot(contains('table-layout: fixed')));
    final original = parse(readerDocument(source, readingMode: false));
    expect(original.querySelector('#outer')!.attributes['width'], '600');
    expect(original.querySelector('[data-reader-layout]'), isNull);
  });

  test('reading mode replaces publisher typography and background', () {
    const source = '''
<style>td { background: white !important }</style>
<body style="background: white">
<table width="600"><tr><td bgcolor="#fff" style="color: purple">
<h2>소제목</h2><strong>강조</strong><a href="https://example.com">링크</a>
</td></tr></table></body>''';
    final reader = parse(readerDocument(source, textSize: ReaderTextSize.large));
    expect(reader.querySelector('td')!.attributes, isEmpty);
    expect(reader.body!.attributes['style'], isNull);
    expect(reader.querySelector('table')!.attributes['width'], isNull);
    expect(reader.head!.text, contains('font-size: 20px'));
    expect(reader.head!.text, isNot(contains('background: white')));
    expect(reader.querySelector('strong')!.text, '강조');
    final original = parse(readerDocument(source, readingMode: false));
    expect(original.body!.attributes['style'], 'background: white');
    expect(original.querySelector('td')!.attributes['style'], 'color: purple');
    expect(original.querySelector('td')!.attributes['bgcolor'], '#fff');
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
