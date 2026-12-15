import 'dart:async';
import 'dart:math';

import 'package:flutter/services.dart' show PlatformException;
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

import '../core/reader_document.dart';
import '../core/reader_theme.dart';
import '../core/reader_translation.dart';
import '../core/ui_messages.dart';
import '../data/article.dart';
import '../data/newsletter_repository.dart';
import '../widgets/article_list.dart';

enum _ReaderTextSize {
  small(90, '작게'),
  standard(100, '기본'),
  large(120, '크게');

  const _ReaderTextSize(this.percent, this.label);

  final int percent;
  final String label;
}

class ReaderScreen extends StatefulWidget {
  const ReaderScreen({
    required this.repository,
    required this.articles,
    required this.startIndex,
    super.key,
  });

  final NewsletterRepository repository;
  final List<Article> articles;
  final int startIndex;

  @override
  State<ReaderScreen> createState() => _ReaderScreenState();
}

class _ReaderScreenState extends State<ReaderScreen> {
  late int _index;
  Article? _article;
  bool _busy = true;
  bool _bookmarkBusy = false;
  bool _showExternalImages = false;
  bool _showTranslation = false;
  Object? _translationRequest;
  ({String subject, String body})? _translation;
  _ReaderTextSize _textSize = _ReaderTextSize.standard;
  int _offset = 0;
  Timer? _positionTimer;
  String? _error;

  @override
  void initState() {
    super.initState();
    _index = widget.startIndex;
    unawaited(_load(_index));
  }

  Future<void> _load(int index) async {
    _flushPosition();
    setState(() {
      _index = index;
      _busy = true;
      _error = null;
      _article = null;
      _showExternalImages = false;
      _showTranslation = false;
      _translationRequest = null;
      _translation = null;
      _offset = 0;
    });
    try {
      final article = await widget.repository.article(widget.articles[index].uid);
      if (!mounted) return;
      if (article == null) {
        setState(() => _error = '이 글은 현재 캐시에 없습니다.');
        return;
      }
      await widget.repository.markRead(article);
      final offset = await widget.repository.readingPosition(article);
      if (mounted) {
        setState(() {
          _offset = offset;
          _article = article;
        });
      }
    } catch (error) {
      if (mounted) setState(() => _error = userError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _onScroll(Article article, int offset) {
    if (!mounted || _article?.uid != article.uid || offset == _offset) return;
    _offset = offset;
    _positionTimer?.cancel();
    _positionTimer = Timer(const Duration(milliseconds: 300), _flushPosition);
  }

  void _flushPosition() {
    final timer = _positionTimer;
    timer?.cancel();
    _positionTimer = null;
    final article = _article;
    if (timer != null && article != null) {
      unawaited(_persistPosition(article, _offset));
    }
  }

  Future<void> _persistPosition(Article article, int offset) async {
    try {
      await widget.repository.saveReadingPosition(article, offset);
    } catch (_) {
      // Losing a saved scroll position should not interrupt reading.
    }
  }

  @override
  void dispose() {
    _flushPosition();
    super.dispose();
  }

  Future<void> _toggleTranslation(Article article) async {
    if (_translation != null) {
      setState(() => _showTranslation = !_showTranslation);
      return;
    }
    final request = Object();
    setState(() => _translationRequest = request);
    try {
      final translation = await translateNewsletter(article.subject, article.htmlBody);
      if (!mounted || _translationRequest != request) return;
      setState(() {
        _translation = translation;
        _showTranslation = true;
      });
    } on PlatformException catch (error) {
      if (mounted && _translationRequest == request) {
        final details = error.details;
        final code = details is Map ? details['code'] : null;
        final reason = details is Map ? details['downloadReason'] : null;
        final message = switch ((error.code, code)) {
          ('translation_download', 101) => '저장 공간이 부족해 번역 모델을 받을 수 없습니다.',
          ('translation_download', _) => '번역 모델을 받을 수 없습니다. 모바일 데이터나 Wi-Fi 연결을 확인한 뒤 다시 시도해 주세요.',
          ('translation_setup', _) => '이 기기에서 번역을 시작할 수 없습니다. 앱을 다시 열어 주세요.',
          _ => '번역 모델이 본문을 처리하지 못했습니다. 다시 시도해 주세요.',
        };
        final reference = switch (error.code) {
          'translation_download' => 'D',
          'translation_setup' => 'S',
          _ => 'T',
        };
        final diagnostic = [
          reference,
          if (code is int) code.toString(),
          if (reason is int) '-$reason',
        ].join();
        showMessage(context, '$message ($diagnostic)');
      }
    } catch (_) {
      if (mounted && _translationRequest == request) {
        showMessage(context, '이 뉴스레터를 번역할 수 없습니다. (R)');
      }
    } finally {
      if (mounted && _translationRequest == request) {
        setState(() => _translationRequest = null);
      }
    }
  }

  Future<void> _bookmark() async {
    final article = _article;
    if (article == null || _bookmarkBusy) return;
    setState(() => _bookmarkBusy = true);
    try {
      await widget.repository.toggleBookmark(article);
      final updated = await widget.repository.article(article.uid);
      if (mounted && updated != null) setState(() => _article = updated);
    } catch (error) {
      if (mounted) showMessage(context, userError(error));
    } finally {
      if (mounted) setState(() => _bookmarkBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final article = _article;
    final translation = _showTranslation ? _translation : null;
    final enabled = !_busy && !_bookmarkBusy;
    return Scaffold(
      appBar: AppBar(
        title: const Text('뉴스레터 읽기'),
        actions: [
          PopupMenuButton<_ReaderTextSize>(
            tooltip: '글자 크기',
            icon: const Icon(Icons.text_fields),
            initialValue: _textSize,
            onSelected: (value) => setState(() => _textSize = value),
            itemBuilder: (_) => [
              for (final size in _ReaderTextSize.values)
                PopupMenuItem(value: size, child: Text(size.label)),
            ],
          ),
        ],
      ),
      body: _busy
          ? const Center(child: CircularProgressIndicator())
          : article == null
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(_error ?? '본문을 읽을 수 없습니다.'),
                  TextButton(onPressed: () => _load(_index), child: const Text('다시 열기')),
                ],
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(translation?.subject ?? article.subject,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 6),
                      Text('${article.senderName} · ${articleDate(article.receivedAt)}',
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: mutedInk)),
                      Wrap(
                        spacing: 4,
                        children: [
                          if (!_showExternalImages)
                            Tooltip(
                              message: '이미지 요청으로 발신자가 열람을 알 수 있습니다.',
                              child: TextButton.icon(
                                onPressed: () => setState(() => _showExternalImages = true),
                                icon: const Icon(Icons.image_outlined),
                                label: const Text('이미지 보기'),
                              ),
                            ),
                          TextButton.icon(
                            onPressed: _translationRequest == null
                                ? () => _toggleTranslation(article)
                                : null,
                            icon: const Icon(Icons.translate),
                            label: Text(switch ((_translationRequest != null, _showTranslation)) {
                              (true, _) => '번역 중…',
                              (false, true) => '원문 보기',
                              _ => '한국어로 번역',
                            }),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: _ArticleWebView(
                    key: ValueKey((article.uid, _showExternalImages, _textSize, _showTranslation)),
                    html: translation?.body ?? article.htmlBody,
                    showExternalImages: _showExternalImages,
                    textSize: _textSize,
                    initialOffset: _offset,
                    onScroll: (offset) => _onScroll(article, offset),
                  ),
                ),
              ],
            ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: ColoredBox(
          color: surface,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              IconButton(
                tooltip: '이전 글',
                onPressed: enabled && _index > 0 ? () => _load(_index - 1) : null,
                icon: const Icon(Icons.chevron_left),
              ),
              IconButton(
                tooltip: article?.isBookmarked == true ? '북마크 삭제' : '북마크 추가',
                onPressed: enabled && article != null ? _bookmark : null,
                icon: Icon(article?.isBookmarked == true ? Icons.bookmark : Icons.bookmark_border),
              ),
              IconButton(
                tooltip: '다음 글',
                onPressed: enabled && _index + 1 < widget.articles.length ? () => _load(_index + 1) : null,
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ArticleWebView extends StatefulWidget {
  const _ArticleWebView({
    required this.html,
    required this.showExternalImages,
    required this.textSize,
    required this.initialOffset,
    required this.onScroll,
    super.key,
  });

  final String html;
  final bool showExternalImages;
  final _ReaderTextSize textSize;
  final int initialOffset;
  final ValueChanged<int> onScroll;

  @override
  State<_ArticleWebView> createState() => _ArticleWebViewState();
}

class _ArticleWebViewState extends State<_ArticleWebView> {
  WebViewController? _controller;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    unawaited(_initialize());
  }

  Future<void> _initialize() async {
    try {
      final controller = WebViewController();
      await controller.setJavaScriptMode(JavaScriptMode.disabled);
      await controller.setBackgroundColor(Colors.white);
      final platform = controller.platform;
      if (platform is AndroidWebViewController) {
        await platform.setTextZoom(widget.textSize.percent);
      }
      await controller.setNavigationDelegate(NavigationDelegate(
        onPageFinished: (_) async {
          if (!mounted) return;
          try {
            await controller.scrollTo(0, widget.initialOffset);
            if (!mounted) return;
            await controller.setOnScrollPositionChange((change) {
              if (mounted) widget.onScroll(max(0, change.y.round()));
            });
          } catch (_) {
            // The platform view can be detached while the page is loading.
          }
        },
        onNavigationRequest: (request) {
          if (request.url == 'about:blank') return NavigationDecision.navigate;
          final uri = externalArticleLink(request.url);
          if (uri != null && request.isMainFrame) unawaited(_openExternal(uri));
          return NavigationDecision.prevent;
        },
      ));
      await controller.loadHtmlString(readerDocument(
        widget.html,
        showExternalImages: widget.showExternalImages,
      ));
      if (mounted) setState(() => _controller = controller);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _openExternal(Uri uri) async {
    try {
      if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
    } catch (_) {
      // A browser might not be installed or available on the device.
    }
    if (mounted) showMessage(context, '브라우저에서 링크를 열 수 없습니다.');
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) return const Center(child: Text('본문을 표시할 수 없습니다.'));
    final controller = _controller;
    return controller == null
        ? const Center(child: CircularProgressIndicator())
        : WebViewWidget(controller: controller);
  }
}
