import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../models/episode.dart';
import '../models/movie.dart';
import '../models/watch.dart';
import '../services/prefs.dart';
import '../theme/app_theme.dart';
import '../theme/glass_card.dart';

/// Dải "Xem tiếp dở" ở đầu trang chi tiết — hiện khi phim đang xem dở (có bản
/// ghi trong [LocalWatchingStore]), ẩn khi chưa từng xem.
///
/// Tự đọc từ [Prefs] theo (nguồn, movie.id); dùng [refresh] để rebuilt lại sau
/// khi quay về từ player (nút "Xem tiếp" vừa cập nhật tiến độ). Riêng việc mở
/// player do parent quyết qua callback — widget này không tự đẩy route.
class ResumeBar extends StatefulWidget {
  final Prefs prefs;
  final Movie movie;

  /// Id nguồn đang xem ở trang này — khóa theo đúng nơi player ghi tiến độ.
  final String sourceId;

  /// Bấm tăng giá trị để bar đọc lại tiến độ (sau khi quay về từ player).
  final ValueListenable<int> refresh;

  /// Mở player đúng tập đang dở (kèm seek chỗ cũ trong PlayerPage).
  final ValueChanged<Episode> onResume;

  /// Mở player tập đầu tiên, bỏ qua tiến độ.
  final VoidCallback onRestart;

  const ResumeBar({
    super.key,
    required this.prefs,
    required this.movie,
    required this.sourceId,
    required this.refresh,
    required this.onResume,
    required this.onRestart,
  });

  @override
  State<ResumeBar> createState() => _ResumeBarState();
}

class _ResumeBarState extends State<ResumeBar> {
  Watch? _watch;

  @override
  void initState() {
    super.initState();
    _reload();
    widget.refresh.addListener(_reload);
  }

  @override
  void dispose() {
    widget.refresh.removeListener(_reload);
    super.dispose();
  }

  /// Tìm bản ghi "đang xem dở" của (nguồn đang xem, phim này). Store gom nhiều
  /// nguồn nên phải lọc đúng nguồn đang xem — nhất quán với nơi player ghi.
  void _reload() {
    final sourceId = widget.sourceId;
    Watch? found;
    for (final w in widget.prefs.localWatching.all()) {
      if (w.source == sourceId && w.movie.id == widget.movie.id) {
        found = w;
        break;
      }
    }
    if (mounted) setState(() => _watch = found);
  }

  @override
  Widget build(BuildContext context) {
    final w = _watch;
    if (w == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: GlassCard(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            // Góc phát đang dở — icon nổi bật để người dùng nhận ra "còn dở".
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                gradient: AppTheme.brandGradient,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(
                Icons.play_arrow_rounded,
                color: Colors.white,
                size: 26,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Tiếp tục xem',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: context.palette.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    w.episodeLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(2),
                    child: LinearProgressIndicator(
                      value: w.progress,
                      minHeight: 3,
                      color: scheme.primary,
                      backgroundColor: scheme.surfaceContainerHighest,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            // Hành động: "Xem từ đầu" (text) + "Xem tiếp" (primary, icon play).
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: widget.onRestart,
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    visualDensity: VisualDensity.compact,
                  ),
                  child: const Text('Từ đầu'),
                ),
                FilledButton.icon(
                  onPressed: () =>
                      widget.onResume(w.toEpisode(movieId: widget.movie.id)),
                  icon: const Icon(Icons.play_arrow_rounded, size: 18),
                  label: const Text('Xem tiếp'),
                  style: FilledButton.styleFrom(
                    minimumSize: AppControl.inlineButtonMinSize,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
