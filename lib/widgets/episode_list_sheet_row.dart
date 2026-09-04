import 'package:flutter/material.dart';

import '../models/episode.dart';
import '../theme/tokens.dart';

/// Một dòng tập trong sheet danh sách tập của màn phát (`episode_list_sheet.dart`).
/// Tái dùng ngôn ngữ thị giác của `EpisodeTile` (ô số tập bo góc, dấu đã xem,
/// tiến độ) nhưng vẫn gọn — không kéo theo toolbar tìm kiếm của trang chi tiết.
class EpisodeListSheetRow extends StatelessWidget {
  final Episode episode;
  final double progress;
  final bool isCurrent;
  final VoidCallback onTap;

  const EpisodeListSheetRow({
    super.key,
    required this.episode,
    required this.onTap,
    this.progress = 0,
    this.isCurrent = false,
  });

  bool get _done => progress >= 0.92;
  bool get _started => progress > 0 && !_done;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = context.palette;
    final name = episode.name.isEmpty ? episode.label : episode.name;
    return ListTile(
      onTap: onTap,
      dense: true,
      selected: isCurrent,
      selectedTileColor: p.accentWash,
      leading: _indexBox(theme, p),
      title: Row(
        children: [
          Flexible(
            child: Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: _done ? p.textFaint : null,
                fontWeight: isCurrent ? FontWeight.w700 : null,
              ),
            ),
          ),
          if (episode.serverName.isNotEmpty) ...[
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              decoration: BoxDecoration(
                color: p.cardBg,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                episode.serverName,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: p.textSecondary,
                ),
              ),
            ),
          ],
        ],
      ),
      subtitle: _started
          ? Padding(
              padding: const EdgeInsets.only(top: 6),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(2),
                child: LinearProgressIndicator(value: progress, minHeight: 3),
              ),
            )
          : null,
      trailing: isCurrent
          ? Text(
              'Đang phát',
              style: theme.textTheme.labelSmall?.copyWith(
                fontWeight: FontWeight.w600,
                color: p.textSecondary,
              ),
            )
          : (_done
                ? Icon(Icons.check_circle, size: 18, color: p.online)
                : Icon(Icons.chevron_right, size: 18, color: p.textFaint)),
    );
  }

  Widget _indexBox(ThemeData theme, AppPalette p) {
    return Container(
      width: 36,
      height: 36,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: _done
            ? p.accentWash
            : (theme.brightness == Brightness.dark
                  ? const Color(0x14FFFFFF)
                  : const Color(0x0D000000)),
        borderRadius: BorderRadius.circular(10),
        border: isCurrent
            ? Border.all(color: p.accentOnSurface, width: 1.5)
            : null,
      ),
      child: Text(
        '${episode.index}',
        style: theme.textTheme.labelSmall?.copyWith(
          fontWeight: FontWeight.w700,
          color: _done ? p.accentOnSurface : p.textPrimary,
        ),
      ),
    );
  }
}
