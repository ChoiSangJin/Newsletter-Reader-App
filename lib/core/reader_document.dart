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

String readerDocument(String source, {bool showExternalImages = false}) {
  final document = html.parse(source);
  for (final node in document.querySelectorAll(
    'script, iframe, frame, frameset, object, embed, form, input, button, '
    'base, link, meta, svg, math, video, audio, source, portal',
  )) {
    node.remove();
  }
  for (final node in document.querySelectorAll('*')) {
    node.attributes.removeWhere((name, _) {
      final key = name.toString().toLowerCase();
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
  final body = document.body?.innerHtml ?? '';
  final imageSources = showExternalImages ? 'data: https:' : 'data:';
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
</style>
</head>
<body>$body</body>
</html>''';
}
