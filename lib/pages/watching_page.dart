import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../models/episode.dart';
import '../models/movie.dart';
import '../models/watch.dart';
import '../services/movie_api.dart';
import '../services/prefs.dart';
import '../theme/glass_card.dart';
import '../theme/tokens.dart';
import '../widgets/status_views.dart';
import 'detail_page.dart';
import 'player_page.dart';

/// Tab "Đang xem": danh sách phim đang xem dở, đọc từ `LocalWatchingStore`
/// (cục bộ, gom mọi nguồn). Dàn **hàng ngang** (poster trái, thông tin giữa,
/// tập + tiến độ phải) — port đúng bố cục danh sách của app đọc truyện.
///
/// Nhóm theo nguồn khi có >1 nguồn; swipe trái để xoá (kèm hoàn tác).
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
    message: 'Chưa xem phim nào',
    hint: 'Vào "Phim mới" chọn một bộ và bắt đầu xem nhé.',
    action: widget.onEmptyAction == null
        ? null
        : FilledButton(
            onPressed: widget.onEmptyAction,
            child: const Text('Xem phim ngay'),
          ),
  );

  /// Gom theo nguồn: chỉ hiện nhóm khi nhiều hơn 1 nguồn (nếu 1 nguồn thì
  /// thẳng danh sách đơn). Danh sách các nguồn luôn theo thứ tự đăng ký.
  Widget _groupedList() {
    final groups = <String, List<Watch>>{};
    for (final w in _items) {
      groups.putIfAbsent(w.source, () => []).add(w);
    }
    final moreThanOne = groups.length > 1;
    // Ưu tiên nguồn đã đăng ký (theo thứ tự registry); nguồn lạ xếp sau.
    final ordered = <String>[
      for (final s in widget.api.sources)
        if (groups.containsKey(s.id)) s.id,
      for (final k in groups.keys)
        if (widget.api.sourceById(k) == null) k,
    ];

    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 8),
      children: [
        for (final key in ordered)
          _SourceGroup(
            label: moreThanOne ? _sourceLabel(key) : null,
            children: [
              for (final w in groups[key]!)
                _WatchRow(
                  watch: w,
                  onRemove: () => _remove(w),
                  onDetail: () => _openDetail(w),
                  onContinue: () => _continue(w),
                ),
            ],
          ),
      ],
    );
  }

  /// Nhãn nguồn cho tiêu đề nhóm — nguồn lạ dùng chính id.
  String _sourceLabel(String id) => widget.api.sourceById(id)?.label ?? id;

  void _openDetail(Watch w) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) =>
            DetailPage(api: widget.api, prefs: widget.prefs, movie: w.movie),
      ),
    );
  }

  /// Nút "Xem tiếp" mở thẳng player ở đúng tập đang dở.
  void _continue(Watch w) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PlayerPage(
          api: widget.api,
          prefs: widget.prefs,
          movie: w.movie,
          episode: _episodeFor(w),
        ),
      ),
    );
  }

  /// Dựng tập để mở player từ một mục "Đang xem" — chưa có tên tập nên dùng
  /// nhãn đầy đủ (mùa + số). Trả lại nguồn dựa theo `movie.id` như thể tập tới
  /// từ danh sách trang chi tiết của cùng phim.
  Episode _episodeFor(Watch w) => Episode(
    movieId: w.movie.id,
    season: w.season,
    index: w.episodeIndex,
    name: w.episodeLabel,
  );
}

/// Một nhóm nguồn trong danh sách — có tiêu đề khi hiển thị nhiều nguồn.
class _SourceGroup extends StatelessWidget {
  final String? label;
  final List<Widget> children;
  const _SourceGroup({required this.children, this.label});

  @override
  Widget build(BuildContext context) {
    if (label == null) return Column(children: children);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
          child: Text(
            label!,
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
              color: context.palette.textSecondary,
            ),
          ),
        ),
        ...children,
      ],
    );
  }
}

/// Một hàng phim trong "Đang xem": poster trái, thông tin giữa, tập + tiến độ
/// phải. Swipe trái để xoá. Bấm nút phát để xem tiếp (mở thẳng player).
class _WatchRow extends StatelessWidget {
  final Watch watch;
  final VoidCallback onRemove;
  final VoidCallback onDetail;
  final VoidCallback onContinue;
  const _WatchRow({
    required this.watch,
    required this.onRemove,
    required this.onDetail,
    required this.onContinue,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final movie = watch.movie;
    return Dismissible(
      key: ValueKey('${watch.source}:${movie.id}'),
      direction: DismissDirection.endToStart,
      onDismissed: (_) => onRemove(),
      background: Container(
        color: scheme.errorContainer,
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 24),
        child: Icon(Icons.delete_outline, color: scheme.onErrorContainer),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
        child: GlassCard(
          onTap: onDetail,
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Poster phim (dọc 2:3). Shadow của card bên ngoài, đừng thêm
              // riêng ở đây để mỗi hàng chỉ một lớp shadow khi cuộn dài.
              _MovieCover(
                url: movie.poster,
                width: 66,
                height: 99,
                scheme: scheme,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      movie.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        height: 1.25,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      _subtitle(movie),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: context.palette.textFaint,
                      ),
                    ),
                    const SizedBox(height: 8),
                    _ProgressRow(watch: watch),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              _Trailing(watch: watch, scheme: scheme, onContinue: onContinue),
            ],
          ),
        ),
      ),
    );
  }

  String _subtitle(Movie m) {
    final parts = <String>[
      if (m.yearLabel.isNotEmpty) m.yearLabel,
      if (m.lang.isNotEmpty) m.lang,
      if (m.quality.isNotEmpty) m.quality,
      if (m.genres.isNotEmpty) m.genres.first,
    ];
    return parts.join(' · ');
  }
}

/// Poster phim dọc, giữ tỉ lệ cố định để mọi hàng cao bằng nhau.
class _MovieCover extends StatelessWidget {
  final String url;
  final double width;
  final double height;
  final ColorScheme scheme;

  const _MovieCover({
    required this.url,
    required this.width,
    required this.height,
    required this.scheme,
  });

  @override
  Widget build(BuildContext context) {
    const radius = BorderRadius.all(Radius.circular(8));
    return ClipRRect(
      borderRadius: radius,
      child: url.isEmpty
          ? Container(
              width: width,
              height: height,
              color: scheme.surfaceContainerHighest,
              child: Icon(Icons.movie_outlined, color: scheme.outline),
            )
          : CachedNetworkImage(
              imageUrl: url,
              width: width,
              height: height,
              fit: BoxFit.cover,
              memCacheWidth: (width * MediaQuery.devicePixelRatioOf(context))
                  .round(),
              placeholder: (_, _) => Container(
                width: width,
                height: height,
                color: scheme.surfaceContainerHighest,
              ),
              errorWidget: (_, _, _) => Container(
                width: width,
                height: height,
                color: scheme.surfaceContainerHighest,
              ),
            ),
    );
  }
}

/// Hàng meta (icon tập + số chương / phim lẻ) + thanh tiến độ bên dưới.
class _ProgressRow extends StatelessWidget {
  final Watch watch;
  const _ProgressRow({required this.watch});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.labelSmall?.copyWith(
      color: context.palette.textSecondary,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.play_circle_outlined, size: 14, color: muted?.color),
            const SizedBox(width: 4),
            Text(watch.episodeLabel, style: muted),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(2),
          child: LinearProgressIndicator(value: watch.progress, minHeight: 3),
        ),
      ],
    );
  }
}

/// Bên phải mỗi hàng: tập đang dở (màu primary) + còn bao nhiêu tập + tên nguồn.
class _Trailing extends StatelessWidget {
  final Watch watch;
  final ColorScheme scheme;
  final VoidCallback onContinue;
  const _Trailing({
    required this.watch,
    required this.scheme,
    required this.onContinue,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final movie = watch.movie;
    // "còn X tập" = tổng trừ đi tập đang dở (tập hiện tại gần nhất watch).
    final remaining =
        movie.hasSeries && movie.episodeTotal > 0 && watch.episodeIndex > 0
        ? (movie.episodeTotal - watch.episodeIndex).clamp(0, movie.episodeTotal)
        : 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Text(
          watch.episodeLabel,
          style: theme.textTheme.labelMedium?.copyWith(
            color: scheme.primary,
            fontWeight: FontWeight.w700,
          ),
        ),
        if (remaining > 0)
          Text(
            'còn $remaining tập',
            style: theme.textTheme.labelSmall?.copyWith(
              color: context.palette.textSecondary,
            ),
          ),
        const SizedBox(height: 10),
        // Nút "Xem tiếp" — mở thẳng player ở đúng tập dở.
        IconButton.filled(
          onPressed: onContinue,
          tooltip: 'Xem tiếp',
          icon: const Icon(Icons.play_arrow_rounded),
          iconSize: 18,
          padding: const EdgeInsets.all(10),
          style: IconButton.styleFrom(
            backgroundColor: scheme.primary,
            foregroundColor: Colors.white,
            minimumSize: const Size(40, 40),
            shape: const CircleBorder(),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          SourceRegistry.byId(watch.source).label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: context.palette.textFaint,
            fontStyle: FontStyle.italic,
          ),
        ),
      ],
    );
  }
}
