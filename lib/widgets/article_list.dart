import 'package:material_ui/material_ui.dart';

import '../core/reader_theme.dart';
import '../data/article.dart';

String articleDate(DateTime time) {
  if (time.millisecondsSinceEpoch == 0) return '날짜 없음';
  final local = time.toLocal();
  final month = local.month.toString().padLeft(2, '0');
  final day = local.day.toString().padLeft(2, '0');
  return '${local.year}.$month.$day';
}

class ArticleList extends StatelessWidget {
  const ArticleList({
    required this.articles,
    required this.emptyMessage,
    required this.onRefresh,
    required this.onOpen,
    required this.onBookmark,
    super.key,
  });

  final List<Article> articles;
  final String emptyMessage;
  final Future<void> Function() onRefresh;
  final ValueChanged<int> onOpen;
  final ValueChanged<Article> onBookmark;

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
        itemCount: articles.isEmpty ? 1 : articles.length,
        separatorBuilder: (_, _) => const SizedBox(height: 8),
        itemBuilder: (context, index) {
          if (articles.isEmpty) {
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 52, horizontal: 16),
              child: Center(child: Text(emptyMessage, textAlign: TextAlign.center)),
            );
          }
          final article = articles[index];
          return Card(
            key: ValueKey(article.uid),
            margin: EdgeInsets.zero,
            color: surface,
            elevation: 0,
            clipBehavior: Clip.antiAlias,
            child: ListTile(
              contentPadding: const EdgeInsets.only(left: 14, right: 4, top: 4, bottom: 4),
              onTap: () => onOpen(index),
              title: Text(article.subject,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontWeight: article.isRead ? FontWeight.w500 : FontWeight.w800),
              ),
              subtitle: Text('${article.senderName}  ·  ${articleDate(article.receivedAt)}',
                maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: mutedInk),
              ),
              leading: article.isRead
                  ? null
                  : Semantics(
                      label: '안 읽음',
                      child: const Icon(Icons.circle, color: accent, size: 9),
                    ),
              trailing: IconButton(
                tooltip: article.isBookmarked ? '북마크 삭제' : '북마크 추가',
                onPressed: () => onBookmark(article),
                color: accent,
                icon: Icon(article.isBookmarked ? Icons.bookmark : Icons.bookmark_border),
              ),
            ),
          );
        },
      ),
    );
  }
}
