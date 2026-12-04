import 'package:html/dom.dart' show Element;
import 'package:html/parser.dart' as html;

Uri? externalArticleLink(String value) {
  final uri = Uri.tryParse(value.trim());
  if (uri == null ||
      (uri.scheme != 'https' && uri.scheme != 'http') ||
      uri.host.isEmpty ||
      uri.userInfo.isNotEmpty) {
    return null;
  }
  return uri;
}

enum ReaderTextSize {
  small(15, '작게'),
  standard(17, '기본'),
  large(20, '크게');

  const ReaderTextSize(this.pixels, this.label);

  final int pixels;
  final String label;
}

bool _isLayoutTable(Element table) {
  final role = table.attributes['role']?.trim().toLowerCase();
  if (role == 'presentation' || role == 'none') return true;
  if (role == 'table' || role == 'grid' || role == 'treegrid') return false;
  if (table.children.any((child) => child.localName == 'caption')) return false;
  // Headers inside a nested data table do not make its wrapper a data table.
  for (final header in table.querySelectorAll('th')) {
    var owner = header.parent;
    while (owner != null && owner.localName != 'table') {
      owner = owner.parent;
    }
    if (identical(owner, table)) return false;
  }
  return true;
}

String readerDocument(
  String source, {
  bool showExternalImages = false,
  bool readingMode = true,
  ReaderTextSize textSize = ReaderTextSize.standard,
}) {
  final document = html.parse(source);
  for (final node in document.querySelectorAll(
    'script, iframe, frame, frameset, object, embed, form, input, button, '
    'base, link, meta, svg, math, video, audio, source, portal',
  )) {
    node.remove();
  }
  if (readingMode) {
    for (final node in document.querySelectorAll('style')) {
      node.remove();
    }
    for (final table in document.querySelectorAll('table')) {
      // Use an app-owned marker, independent of publisher-supplied attributes.
      table.attributes.remove('data-reader-layout');
      if (_isLayoutTable(table)) table.attributes['data-reader-layout'] = '';
    }
  }
  for (final node in document.querySelectorAll('*')) {
    node.attributes.removeWhere((name, _) {
      final key = name.toString().toLowerCase();
      if (readingMode) {
        if (key == 'width' || key == 'height') return node.localName != 'img';
        if (const {'style', 'bgcolor', 'color', 'face', 'size'}.contains(key)) {
          return true;
        }
      }
      return key.startsWith('on') ||
          key == 'target' ||
          key == 'ping' ||
          key == 'srcset' ||
          key == 'srcdoc' ||
          key == 'background';
    });
    if (node.localName == 'a') {
      final link = externalArticleLink(node.attributes['href'] ?? '');
      if (link == null) {
        node.attributes.remove('href');
      } else {
        node.attributes['href'] = link.toString();
      }
    }
    if (node.localName == 'img') {
      final src = node.attributes['src']?.trim();
      if (src == null || src.isEmpty || src.toLowerCase().startsWith('data:')) {
        continue;
      }
      final uri = externalArticleLink(src.startsWith('//') ? 'https:$src' : src);
      if (uri?.scheme == 'https' && showExternalImages) {
        node.attributes['src'] = uri.toString();
      } else if (uri != null) {
        final alt = node.attributes['alt']?.trim();
        node.replaceWith(Element.tag('span')
          ..classes.add('reader-hidden-image')
          ..text = alt == null || alt.isEmpty ? '외부 이미지 숨김' : '외부 이미지 숨김 · $alt');
      }
    }
  }
  final styles = document.head?.querySelectorAll('style')
      .map((style) => style.outerHtml)
      .join('\n') ?? '';
  final body = document.body?.outerHtml ?? '<body></body>';
  final imageSources = showExternalImages ? 'data: https:' : 'data:';
  final readingStyles = readingMode ? '''
html, body { background: #FBF5DD; }
body { max-width: 68ch; margin-inline: auto; padding: 20px;
       color: #253229; font-size: ${textSize.pixels}px; line-height: 1.75;
       word-break: keep-all; overflow-wrap: anywhere; }
p, blockquote, ul, ol { margin-block: 0.7em 1em; }
h1, h2, h3, h4, h5, h6 { color: #0D530E; line-height: 1.35;
                         margin-block: 1.1em 0.45em; }
a { text-decoration: underline; text-underline-offset: 0.16em; }
table { border-collapse: collapse; }
td, th { overflow-wrap: anywhere; }
table[data-reader-layout],
table[data-reader-layout] > :is(thead, tbody, tfoot, tr),
table[data-reader-layout] > :is(thead, tbody, tfoot) > tr,
table[data-reader-layout] > tr > :is(td, th),
table[data-reader-layout] > :is(thead, tbody, tfoot) > tr > :is(td, th) {
  display: block; box-sizing: border-box; width: 100% !important;
  margin: 0; padding: 0;
}
table[data-reader-layout] > :is(colgroup, col) { display: none; }
''' : '';
  return '''
<!doctype html>
<html lang="ko">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta http-equiv="Content-Security-Policy" content="default-src 'none'; img-src $imageSources; style-src 'unsafe-inline'; base-uri 'none'; form-action 'none'">
<meta name="referrer" content="no-referrer">
$styles
<style>
html { background: #FBF5DD; }
body { margin: 0; padding: 16px; font-family: system-ui, sans-serif;
       color: #0D530E; line-height: 1.55; overflow-wrap: anywhere; }
img, table, td, div { max-width: 100% !important; }
img { height: auto !important; }
table { width: 100% !important; }
pre { white-space: pre-wrap; }
a { color: #306D29; }
.reader-hidden-image { display: inline-block; color: #4A5D46; background: #E7E1B1;
                       padding: 4px 8px; border-radius: 4px; font-size: 0.85em; }
$readingStyles
</style>
</head>
$body
</html>''';
}
