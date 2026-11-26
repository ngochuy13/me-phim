import 'package:flutter/material.dart';

import '../models/episode.dart';
import '../theme/tokens.dart';
import 'episode_list_sheet_row.dart';

/// Danh sách tập mở **ngay trong màn phát** — chạm một tập là nhảy tới mà không
/// phải thoát ra trang chi tiết. Là bản port của `reader_chapter_list_sheet` của
/// me-truyen-chu: đặt tập đang phát về giữa khung nhìn, tô đậm dòng hiện tại,
/// hiện tiến độ từng tập, đóng và trả về tập được chọn (hoặc `null` nếu đóng).
///
/// Nhận [progressOf] tra tiến độ từng tập (0..1) — parent (màn phát) có sẵn
/// store + nguồn nên đọc bảng một lần rồi truyền hàm tra vào, sheet không phải
/// tự biết nguồn/`movieId`/cách khoá tập.
Future<Episode?> showEpisodeList(
  BuildContext context, {
  required List<Episode> episodes,
  required Episode current,
  required double Function(Episode) progressOf,
}) {
  return showModalBottomSheet<Episode>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _EpisodeListSheet(
      episodes: episodes,
      current: current,
      progressOf: progressOf,
    ),
  );
}

/// Cao mỗi dòng — cố định để tính đúng chỗ cuộn tới tập đang phát mà không phải
/// dựng cả vài trăm dòng (`ListView.builder` với `itemExtent`).
const double _kRowExtent = 56;

class _EpisodeListSheet extends StatefulWidget {
  final List<Episode> episodes;
  final Episode current;
  final double Function(Episode) progressOf;

  const _EpisodeListSheet({
    required this.episodes,
    required this.current,
    required this.progressOf,
  });

  @override
  State<_EpisodeListSheet> createState() => _EpisodeListSheetState();
}

class _EpisodeListSheetState extends State<_EpisodeListSheet> {
  late final ScrollController _scroll;
  late final int _currentIndex = _indexOf(widget.current);

  String _query = '';

  @override
  void initState() {
    super.initState();
    _scroll = ScrollController(
      initialScrollOffset: _currentIndex < 0 ? 0 : _currentIndex * _kRowExtent,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) => _centerCurrent());
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// Đưa tập đang phát về giữa khung nhìn cho dễ thấy.
  void _centerCurrent() {
    if (_currentIndex < 0 || !_scroll.hasClients) return;
    final viewport = _scroll.position.viewportDimension;
    final target = (_currentIndex + 0.5) * _kRowExtent - viewport / 2;
    _scroll.jumpTo(target.clamp(0.0, _scroll.position.maxScrollExtent));
  }

  /// Vị trí của [ep] trong danh sách; -1 nếu không khớp (mở thẳng từ "Đang xem"
  /// có thể không có danh sách đầy đủ).
  int _indexOf(Episode ep) {
    for (var i = 0; i < widget.episodes.length; i++) {
      final e = widget.episodes[i];
      if (e.season == ep.season && e.index == ep.index) return i;
    }
    return -1;
  }

  bool _matchesQuery(Episode e) {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return true;
    return e.name.toLowerCase().contains(q) ||
        e.label.toLowerCase().contains(q);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final media = MediaQuery.of(context);
    final visible = <Episode>[
      for (final e in widget.episodes)
        if (_matchesQuery(e)) e,
    ];
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: media.size.height * 0.82),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Header(theme: theme, count: widget.episodes.length),
          // Thanh tìm "Nhảy tới tập" — bộ dài vài trăm tập thì lướt không nổi.
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: TextField(
              onChanged: (v) => setState(() => _query = v),
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                isDense: true,
                hintText: 'Nhảy tới tập…',
                prefixIcon: const Icon(Icons.search, size: 18),
                suffixIcon: _query.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Xoá',
                        icon: const Icon(Icons.close, size: 18),
                        onPressed: () => setState(() => _query = ''),
                      ),
              ),
            ),
          ),
          Expanded(
            child: Scrollbar(
              controller: _scroll,
              child: ListView.builder(
                controller: _scroll,
                itemExtent: _kRowExtent,
                padding: EdgeInsets.only(bottom: media.viewPadding.bottom + 8),
                itemCount: visible.length,
                itemBuilder: (context, i) {
                  final e = visible[i];
                  final cur =
                      _currentIndex >= 0 &&
                      (e.season, e.index) ==
                          (widget.current.season, widget.current.index);
                  return EpisodeListSheetRow(
                    episode: e,
                    progress: widget.progressOf(e),
                    isCurrent: cur,
                    onTap: () => Navigator.of(context).pop(e),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  final ThemeData theme;
  final int count;
  const _Header({required this.theme, required this.count});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 8, 6),
      child: Row(
        children: [
          Text(
            'Danh sách tập',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '$count tập',
            style: theme.textTheme.bodySmall?.copyWith(color: p.textSecondary),
          ),
          const Spacer(),
          IconButton(
            tooltip: 'Đóng',
            onPressed: () => Navigator.of(context).pop(),
            icon: Icon(Icons.close, color: p.textSecondary),
          ),
        ],
      ),
    );
  }
}
