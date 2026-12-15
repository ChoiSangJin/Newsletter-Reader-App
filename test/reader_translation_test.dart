import 'package:flutter_test/flutter_test.dart';
import 'package:html/parser.dart';
import 'package:newsletter_reader/core/reader_document.dart';
import 'package:newsletter_reader/core/reader_translation.dart';

void main() {
  test('translates paragraphs while retaining inline tags and table data', () async {
    final batches = <List<String>>[];
    final result = await translateNewsletter(
      'OpenAI launches today',
      '<p>Read <a href="https://example.com">the story</a>.</p>'
      '<table><tr><td>NVDA</td><td>+0.06%</td></tr></table>'
      '<img src="https://example.com/image.png"><script>ignore me</script>',
      translate: (texts) async {
        batches.add(texts);
        return texts.map((text) => text
            .replaceFirst('launches today', '오늘 출시')
            .replaceFirst('Read', '읽기')
            .replaceFirst('the story', '기사')).toList();
      },
    );
    expect(batches, hasLength(1));
    expect(batches.single.last, contains('Read \uE0001\uE001 the story'));
    expect(result.subject, 'OpenAI 오늘 출시');
    final document = parse(readerDocument(result.body, showExternalImages: true));
    expect(document.querySelector('p')!.text, '읽기 기사.');
    expect(document.querySelector('a')!.attributes['href'], 'https://example.com');
    expect(document.querySelectorAll('td').map((cell) => cell.text), ['NVDA', '+0.06%']);
    expect(document.querySelector('img')!.attributes['src'], 'https://example.com/image.png');
    expect(document.querySelector('script'), isNull);
  });

  test('retries spans if the model removes formatting markers', () async {
    final result = await translateNewsletter(
      '제목',
      '<p>Hello <strong>world</strong></p>',
      translate: (texts) async => [
        for (final text in texts)
          switch (text) {
            'Hello' => '안녕',
            'world' => '세계',
            _ => '안녕 세계',
          },
      ],
    );
    expect(result.subject, '제목');
    final document = parse(result.body);
    expect(document.querySelector('p')!.text, '안녕 세계');
    expect(document.querySelector('strong')!.text, '세계');
  });
}
