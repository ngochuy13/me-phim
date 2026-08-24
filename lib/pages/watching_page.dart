import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../models/watch.dart';
import '../services/movie_api.dart';
import '../services/prefs.dart';
import '../widgets/status_views.dart';
import 'detail_page.dart';

/// Tab "Đang xem": danh sách phim đang xem dở, đọc từ `LocalWatchingStore` (cục
/// bộ, gom mọi nguồn). Nhóm theo nguồn khi có nhiều hơn 1 nguồn; swipe để xoá.
class WatchingPage extends StatefulWidget {
  final MovieApi api;
  final Prefs prefs;
  final ValueListenable<int> refreshTrigger;

  /// AppShell truyền để nút "Xem phim ngay" nhảy được sang tab Phim mới.
  final VoidCallback? onEmptyAction;
  const WatchingPage({
    super.key,
    required this.api,
    required this.prefs,
    required this.refreshTrigger,
    this.onEmptyAction,
  });

  @override
  State<WatchingPage> createState() => _WatchingPageState();
}

class _WatchingPageState extends State<WatchingPage> {
  List<Watch> _items = const [];

  @override
  void initState() {
    super.initState();
    _reload();
    widget.refreshTrigger.addListener(_reload);
  }

  @override
  void dispose() {
    widget.refreshTrigger.removeListener(_reload);
    super.dispose();
  }

  void _reload() {
    if (!mounted) return;
    setState(() {
      _items = widget.prefs.localWatching.all();
      // Mới nhất trước.
      _items.sort(
        (a, b) => (b.updatedAt ?? DateTime(1970)).compareTo(
          a.updatedAt ?? DateTime(1970),
        ),
      );
    });
  }

  Future<void> _remove(Watch w) async {
    await widget.prefs.localWatching.remove(w.source, w.movie.id);
    if (!mounted) return;
    // Undo: đưa lại mục vừa xoá.
    final restored = _items;
    setState(() => _items = _items.where((e) => e != w).toList());
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Đã xoá "${w.movie.title}" khỏi danh sách.'),
        action: SnackBarAction(
          label: 'Hoàn tác',
          onPressed: () async {
            await widget.prefs.localWatching.record(w.source, watch: w);
            setState(() => _items = restored);
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Đang xem')),
      body: _items.isEmpty ? _empty() : _groupedList(),
    );
  }

  Widget _empty() => EmptyView(
    icon: Icons.play_circle_outline,
    title: 'Chưa xem phim nào',
    hint: 'Vào "Phim mới" chọn một bộ và bắt đầu xem nhé.',
    actionLabel: 'Xem phim ngay',
    onAction: widget.onEmptyAction,
  );

  Widget _groupedList() {
    // Gom theo nguồn khi có nhiều hơn 1 nguồn — cần danh sách nguồn.
    return ListView.builder(
      padding: const EdgeInsets.symmetric(vertical: 8),
      itemCount: _items.length,
      itemBuilder: (context, i) => _WatchTile(
        watch: _items[i],
        onRemove: () => _remove(_items[i]),
        onTap: () {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => DetailPage(
                api: widget.api,
                prefs: widget.prefs,
                movie: _items[i].movie,
              ),
            ),
          );
        },
      ),
    );
  }
}

class _WatchTile extends StatelessWidget {
  final Watch watch;
  final VoidCallback onRemove;
  final VoidCallback onTap;
  const _WatchTile({
    required this.watch,
    required this.onRemove,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Dismissible(
      key: ValueKey('${watch.source}:${watch.movie.id}'),
      direction: DismissDirection.endToStart,
      onDismissed: (_) => onRemove(),
      background: Container(
        color: scheme.errorContainer,
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        child: Icon(Icons.delete_outline, color: scheme.onErrorContainer),
      ),
      child: ListTile(
        onTap: onTap,
        leading: ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: watch.movie.poster.isEmpty
              ? Container(
                  width: 48,
                  height: 64,
                  color: scheme.surfaceContainerHighest,
                )
              : CachedNetworkImage(
                  imageUrl: watch.movie.poster,
                  width: 48,
                  height: 64,
                  fit: BoxFit.cover,
                  // Cache + để lưới COI lại đúng kích thước ô — không tải ảnh
                  // full-size cho thumbnail 48px.
                  memCacheWidth: (48 * MediaQuery.devicePixelRatioOf(context))
                      .round(),
                  placeholder: (_, _) =>
                      Container(color: scheme.surfaceContainerHighest),
                  errorWidget: (_, _, _) =>
                      Container(color: scheme.surfaceContainerHighest),
                ),
        ),
        title: Text(
          watch.movie.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(watch.episodeLabel),
            const SizedBox(height: 4),
            ClipRRect(
              borderRadius: BorderRadius.circular(2),
              child: LinearProgressIndicator(
                value: watch.progress,
                minHeight: 3,
              ),
            ),
          ],
        ),
        trailing: IconButton(
          icon: const Icon(Icons.play_arrow_rounded),
          tooltip: 'Xem tiếp',
          onPressed: onTap,
        ),
      ),
    );
  }
}
