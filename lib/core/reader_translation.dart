import 'package:flutter/services.dart';
import 'package:html/dom.dart';
import 'package:html/parser.dart' as html;

const _channel = MethodChannel('newsletter_reader/translation');

Future<({String subject, String body})> translateNewsletter(
  String subject,
  String body, {
  Future<List<String?>> Function(List<String>)? translate,
}) async {
  final document = html.parse(body);
  final title = Text(subject);
  final groups = <List<Text>>[
    [title],
  ];
  const blocks = {
    'article', 'blockquote', 'br', 'div', 'h1', 'h2', 'h3', 'h4', 'h5',
    'h6', 'hr', 'li', 'p', 'section', 'table', 'td', 'th', 'tr',
  };
  const ignored = {
    'code', 'embed', 'form', 'iframe', 'math', 'noscript', 'object', 'pre',
    'script', 'style', 'svg', 'template',
  };
  List<Text>? group;

  void visit(Node node) {
    if (node is Text) {
      if (node.data.trim().isNotEmpty) {
        if (group == null) groups.add(group = []);
        group!.add(node);
      }
      return;
    }
    final tag = node is Element ? node.localName : null;
    if (ignored.contains(tag)) {
      group = null;
      return;
    }
    if (blocks.contains(tag)) group = null;
    for (final child in node.nodes) {
      visit(child);
    }
    if (blocks.contains(tag)) group = null;
  }

  visit(document.body!);
  final run = translate ?? (texts) async =>
      (await _channel.invokeListMethod<String?>('englishToKorean', texts))!;

  final paragraphs = groups.map(_TranslationParagraph.new).toList();
  Future<Map<String, String?>> translateUnique(Iterable<String> sources) async {
    final unique = sources.where(_hasEnglish).toSet().toList();
    if (unique.isEmpty) return {};
    final results = await run(unique);
    if (results.length != unique.length) {
      throw StateError('Incomplete translation');
    }
    return Map.fromIterables(unique, results);
  }

  final translated = await translateUnique(paragraphs.map((p) => p.source));
  final retry = <_TranslationParagraph>[];
  for (final paragraph in paragraphs) {
    if (!translated.containsKey(paragraph.source)) continue;
    final result = translated[paragraph.source];
    if (result == null || !paragraph.apply(result)) retry.add(paragraph);
  }
  // Some model outputs drop formatting markers. Preserve the markup by
  // retrying only the affected paragraphs as individual translatable spans.
  final spans = await translateUnique(retry.expand((p) => p.spans));
  for (final paragraph in retry) {
    paragraph.apply(paragraph.join(paragraph.spans.map((s) => spans[s] ?? s)));
  }
  if (translated.isNotEmpty &&
      translated.values.every((text) => text == null || text.trim().isEmpty) &&
      spans.values.every((text) => text == null || text.trim().isEmpty)) {
    throw const FormatException('No translated text');
  }
  return (subject: title.data, body: document.outerHtml);
}

bool _hasEnglish(String text) => RegExp(r'[a-zA-Z]').hasMatch(text);

class _TranslationParagraph {
  _TranslationParagraph(this.nodes) {
    for (final node in nodes) {
      var end = 0;
      for (final match in _protected.allMatches(node.data)) {
        _add(node.data.substring(end, match.start), translate: true);
        _add(match[0]!, translate: false);
        end = match.end;
      }
      _add(node.data.substring(end), translate: true);
      _parts.add(null);
    }
  }

  static final _protected = RegExp(
    r'https?://[^\s<>]+|[\w.+-]+@[\w.-]+\.[a-zA-Z]+|'
    r'\b(?:OpenAI|Stripe)\b|\b[A-Z][A-Z0-9]{1,}\b|'
    r'\b[a-zA-Z]*[a-z][A-Z][a-zA-Z]*\b|'
    r'[+$€£₩−-]?\d[\d,.]*(?:%|[KMB]\b)?',
  );

  final List<Text> nodes;
  final _parts = <String?>[];
  final spans = <String>[];
  final _leading = <String>[];
  final _trailing = <String>[];

  void _add(String value, {required bool translate}) {
    final trimmed = value.trim();
    if (translate && _hasEnglish(trimmed) &&
        !RegExp(r'[가-힣]').hasMatch(trimmed)) {
      _parts.add('');
      spans.add(trimmed);
      _leading.add(value.substring(0, value.indexOf(trimmed)));
      _trailing.add(value.substring(value.indexOf(trimmed) + trimmed.length));
    } else if (value.isNotEmpty) {
      _parts.add(value);
    }
  }

  String get source => join(spans);

  // Use numbered markers to detect dropped, reordered or duplicated spans.
  static String _marker(int index) => '\uE000$index\uE001';

  String join(Iterable<String> values) {
    final list = values.toList();
    return [
      for (var i = 0; i < list.length; i++) ...[
        if (i != 0) _marker(i),
        list[i],
      ],
    ].join(' ');
  }

  bool apply(String translation) {
    final markers = RegExp(r'\uE000(\d+)\uE001');
    final matches = markers.allMatches(translation).toList();
    if (matches.length != spans.length - 1) return false;
    for (var i = 0; i < matches.length; i++) {
      if (matches[i][1] != '${i + 1}') return false;
    }
    final pieces = translation.split(markers).map((s) => s.trim()).toList();
    if (pieces.any((s) => s.isEmpty || s.contains('\uE000') || s.contains('\uE001'))) {
      return false;
    }
    var node = 0;
    var span = 0;
    var buffer = StringBuffer();
    for (final part in _parts) {
      if (part == null) {
        nodes[node++].data = buffer.toString();
        buffer = StringBuffer();
      } else if (part.isEmpty) {
        buffer.write('${_leading[span]}${pieces[span]}${_trailing[span]}');
        span++;
      } else {
        buffer.write(part);
      }
    }
    return true;
  }
}
