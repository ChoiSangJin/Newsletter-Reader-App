import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/app_identity.dart';
import '../core/reader_theme.dart';
import '../core/ui_messages.dart';
import '../data/article.dart';
import '../data/newsletter_repository.dart';
import '../widgets/article_list.dart';
import 'reader_screen.dart';
import 'settings_screen.dart';

class LibraryScreen extends StatefulWidget {
  const LibraryScreen({
    required this.repository,
    required this.mailbox,
    required this.onLogout,
    super.key,
  });

  final NewsletterRepository repository;
  final String mailbox;
  final VoidCallback onLogout;

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  late String _mailbox;
  int _tab = 0;
  ArticleFilter _filter = ArticleFilter.all;
  List<Article> _articles = const [];
  List<SubscriptionSummary> _subscriptions = const [];
  final _bookmarking = <int>{};
  final _search = TextEditingController();
  DateTime? _lastSync;
  int? _newCount;
  bool _syncing = false;
  bool _settingsBusy = false;
  String? _error;
  int _loadRevision = 0;

  NewsletterRepository get _repository => widget.repository;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _mailbox = widget.mailbox;
    unawaited(_loadCache());
    unawaited(_refresh());
  }

  Future<void> _loadCache() async {
    final revision = ++_loadRevision;
    try {
      final (articles, subscriptions, lastSync) = await (
        _repository.articles(),
        _repository.subscriptions(),
        _repository.lastSync(),
      ).wait;
      if (!mounted || revision != _loadRevision) return;
      setState(() {
        _articles = articles;
        _subscriptions = subscriptions;
        _lastSync = lastSync;
      });
    } catch (error) {
      if (mounted && revision == _loadRevision) {
        setState(() => _error = userError(error));
      }
    }
  }

  Future<void> _refresh() async {
    if (_syncing || _settingsBusy) return;
    setState(() {
      _syncing = true;
      _error = null;
    });
    try {
      final count = await _repository.synchronize();
      if (mounted) setState(() => _newCount = count);
    } catch (error) {
      if (mounted) setState(() => _error = userError(error));
    } finally {
      if (mounted) {
        await _loadCache();
        if (mounted) setState(() => _syncing = false);
      }
    }
  }

  Future<void> _bookmark(Article article) async {
    if (_settingsBusy || !_bookmarking.add(article.uid)) return;
    try {
      await _repository.toggleBookmark(article);
      if (mounted) await _loadCache();
    } catch (error) {
      if (mounted) showMessage(context, userError(error));
    } finally {
      _bookmarking.remove(article.uid);
    }
  }

  Future<void> _open(List<Article> articles, int index) async {
    await Navigator.of(context).push<void>(MaterialPageRoute(
      builder: (_) => ReaderScreen(repository: _repository, articles: articles, startIndex: index),
    ));
    if (mounted) await _loadCache();
  }

  Future<void> _openSubscription(SubscriptionSummary subscription) async {
    await Navigator.of(context).push<void>(MaterialPageRoute(
        builder: (_) => _SubscriptionScreen(
          subscription: subscription,
          articles: () => _articles.where(
            (article) => article.senderEmail.toLowerCase() == subscription.email.toLowerCase(),
          ).toList(growable: false),
          refresh: _refresh,
          open: _open,
          bookmark: _bookmark,
        ),
    ));
  }

  Future<void> _changeMailbox() async {
    if (_settingsBusy || _syncing) return;
    setState(() => _settingsBusy = true);
    var changed = false;
    try {
      final boxes = await _repository.mailboxes();
      if (!mounted) return;
      final selected = await showMailboxChooser(context, boxes, _mailbox);
      if (!mounted || selected == null || selected == _mailbox) return;
      await _repository.changeMailbox(selected);
      if (!mounted) return;
      setState(() {
        _mailbox = selected;
        _articles = const [];
        _subscriptions = const [];
        _filter = ArticleFilter.all;
        _search.clear();
        _lastSync = null;
        _newCount = null;
        _error = null;
        _tab = 0;
      });
      changed = true;
    } catch (error) {
      if (mounted) showMessage(context, userError(error));
    } finally {
      if (mounted) setState(() => _settingsBusy = false);
    }
    if (changed && mounted) await _refresh();
  }

  Future<void> _confirmAndRun({
    required String title,
    required String details,
    required Future<void> Function() action,
    required VoidCallback onDone,
  }) async {
    if (_settingsBusy || _syncing) return;
    final confirmed = await confirmSettingsAction(context, title, details);
    if (!mounted || !confirmed || _syncing || _settingsBusy) return;
    setState(() => _settingsBusy = true);
    try {
      await action();
      if (mounted) onDone();
    } catch (error) {
      if (mounted) showMessage(context, userError(error));
    } finally {
      if (mounted) setState(() => _settingsBusy = false);
    }
  }

  Future<void> _clear() => _confirmAndRun(
    title: '로컬 캐시 초기화',
    details: '기기에 저장된 글, 읽음 상태와 북마크가 삭제됩니다. 네이버 메일은 그대로 유지됩니다.',
    action: _repository.clearCache,
    onDone: () {
      setState(() {
        _articles = const [];
        _subscriptions = const [];
        _lastSync = null;
        _newCount = null;
        _error = null;
      });
      unawaited(_loadCache());
      showMessage(context, '로컬 캐시를 비웠습니다.');
    },
  );

  Future<void> _logout() => _confirmAndRun(
    title: '로그아웃',
    details: '기기에 저장된 계정 정보와 뉴스레터 캐시가 삭제됩니다.',
    action: _repository.logout,
    onDone: widget.onLogout,
  );

  Widget _feed() {
    final query = _search.text.trim().toLowerCase();
    final visible = _articles.where((article) {
      final matchesFilter = switch (_filter) {
        ArticleFilter.all => true,
        ArticleFilter.unread => !article.isRead,
        ArticleFilter.bookmarked => article.isBookmarked,
      };
      return matchesFilter && (query.isEmpty ||
          article.subject.toLowerCase().contains(query) ||
          article.senderName.toLowerCase().contains(query) ||
          article.senderEmail.toLowerCase().contains(query));
    }).toList(growable: false);
    final last = _lastSync;
    final time = last == null ? null : TimeOfDay.fromDateTime(last).format(context);
    final result = _error != null
        ? '동기화 실패 · 저장된 글은 계속 읽을 수 있어요'
        : _syncing
        ? '동기화 중'
        : switch (_newCount) {
            null => '아직 동기화 결과가 없어요',
            0 => '새 글 없음',
            final count => '새 글 $count개',
          };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: TextField(
            controller: _search,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: '제목 또는 발신자 검색',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: query.isEmpty ? null : IconButton(
                onPressed: () => setState(_search.clear),
                tooltip: '검색어 지우기',
                icon: const Icon(Icons.clear),
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
          child: Text(
            time == null ? result : '$result · 마지막 동기화 ${articleDate(last!)} $time',
            style: const TextStyle(color: mutedInk, fontSize: 12),
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(16, 2, 16, 6),
          child: Row(
            spacing: 8,
            children: [
              for (final filter in ArticleFilter.values)
                FilterChip(
                  label: Text(switch (filter) {
                    ArticleFilter.all => '전체',
                    ArticleFilter.unread => '안 읽음',
                    ArticleFilter.bookmarked => '북마크',
                  }),
                  selected: _filter == filter,
                  showCheckmark: false,
                  backgroundColor: surface,
                  selectedColor: accent,
                  labelStyle: TextStyle(color: _filter == filter ? paper : ink),
                  onSelected: (_) => setState(() => _filter = filter),
                ),
            ],
          ),
        ),
        if (visible.isEmpty && (query.isNotEmpty || _filter != ArticleFilter.all))
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () => setState(() {
                _search.clear();
                _filter = ArticleFilter.all;
              }),
              child: const Text('필터 초기화'),
            ),
          ),
        Expanded(
          child: ArticleList(
            articles: visible,
            emptyMessage: query.isNotEmpty ? '검색 조건에 맞는 글이 없습니다.' : switch (_filter) {
              ArticleFilter.all => _syncing ? '뉴스레터를 불러오는 중입니다.' : '저장된 글이 없습니다. 아래로 당겨 새로고침하세요.',
              ArticleFilter.unread => '안 읽은 글이 없습니다.',
              ArticleFilter.bookmarked => '북마크한 글이 없습니다.',
            },
            onRefresh: _refresh,
            onOpen: (index) => _open(visible, index),
            onBookmark: _bookmark,
          ),
        ),
      ],
    );
  }

  Widget _senders() {
    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          if (_subscriptions.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 44),
              child: Center(child: Text('뉴스레터를 동기화하면 구독처가 표시됩니다.')),
            ),
          for (final sender in _subscriptions)
            Card(
              color: surface,
              elevation: 0,
              child: ListTile(
                leading: const Icon(Icons.mail_outline),
                title: Text(sender.name),
                subtitle: Text('전체 ${sender.total}개 · 안 읽음 ${sender.unread}개'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _openSubscription(sender),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final body = switch (_tab) {
      0 => _feed(),
      1 => _senders(),
      _ => SettingsScreen(
        mailbox: _mailbox,
        enabled: !_syncing && !_settingsBusy,
        onChangeMailbox: _changeMailbox,
        onClear: _clear,
        onLogout: _logout,
      ),
    };
    return Scaffold(
      appBar: AppBar(
        title: Text(switch (_tab) {0 => appName, 1 => '구독처', _ => '설정'},
          style: const TextStyle(fontWeight: FontWeight.w800)),
        actions: [
          if (_tab == 0)
            IconButton(
              tooltip: '새로고침',
              onPressed: _syncing || _settingsBusy ? null : _refresh,
              icon: const Icon(Icons.refresh),
            ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            if (_syncing || _settingsBusy) const LinearProgressIndicator(),
            if (_error case final error? when _tab != 2)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
                child: Row(
                  children: [
                    Expanded(child: Text(error, style: TextStyle(color: Theme.of(context).colorScheme.error))),
                    TextButton(onPressed: _syncing ? null : _refresh, child: const Text('다시 시도')),
                  ],
                ),
              ),
            Expanded(child: body),
          ],
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: _settingsBusy ? null : (index) => setState(() => _tab = index),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.article_outlined), selectedIcon: Icon(Icons.article), label: '홈'),
          NavigationDestination(icon: Icon(Icons.inbox_outlined), selectedIcon: Icon(Icons.inbox), label: '구독처'),
          NavigationDestination(icon: Icon(Icons.settings_outlined), selectedIcon: Icon(Icons.settings), label: '설정'),
        ],
      ),
    );
  }
}

class _SubscriptionScreen extends StatefulWidget {
  const _SubscriptionScreen({
    required this.subscription,
    required this.articles,
    required this.refresh,
    required this.open,
    required this.bookmark,
  });

  final SubscriptionSummary subscription;
  final List<Article> Function() articles;
  final Future<void> Function() refresh;
  final Future<void> Function(List<Article>, int) open;
  final Future<void> Function(Article) bookmark;

  @override
  State<_SubscriptionScreen> createState() => _SubscriptionScreenState();
}

class _SubscriptionScreenState extends State<_SubscriptionScreen> {
  Future<void> _update(Future<void> action) async {
    await action;
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final articles = widget.articles();
    return Scaffold(
      appBar: AppBar(title: Text(widget.subscription.name, overflow: TextOverflow.ellipsis)),
      body: SafeArea(
        top: false,
        child: ArticleList(
          articles: articles,
          emptyMessage: '이 구독처에 저장된 글이 없습니다.',
          onRefresh: () => _update(widget.refresh()),
          onOpen: (index) => _update(widget.open(articles, index)),
          onBookmark: (article) => _update(widget.bookmark(article)),
        ),
      ),
    );
  }
}
