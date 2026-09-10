import 'package:flutter/material.dart';

import '../models/movie.dart';
import '../services/source/source_registry.dart';
import '../theme/tokens.dart';

/// Dải chọn nguồn khi cùng một bộ phim có mặt ở nhiều nguồn.
///
/// Trang chủ gộp các bản cùng một phim thành một thẻ. Người dùng vẫn cần đổi
/// được nguồn ngay tại đây: nguồn đang xem có thể thiếu tập mới, link chết, hay
/// chỉ có metadata — mà phim thì vẫn nằm nguyên ở nguồn bên cạnh.
///
/// Tự ẩn khi phim chỉ có một nguồn.
class MirrorSourceBar extends StatelessWidget {
  /// Bản đang xem — [Movie.mirrors] là các bản ở nguồn khác.
  final Movie movie;

  /// Chọn một bản khác để xem. Trả về đúng [Movie] của nguồn được chọn.
  final ValueChanged<Movie> onPick;

  const MirrorSourceBar({
    super.key,
    required this.movie,
    required this.onPick,
  });

  @override
  Widget build(BuildContext context) {
    if (movie.mirrors.isEmpty) return const SizedBox.shrink();
    final palette = context.palette;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.tight),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.layers_outlined, size: 13, color: palette.textFaint),
              const SizedBox(width: 5),
              Text(
                'Phim này có ở ${movie.sourceCount} nguồn',
                style: Theme.of(
                  context,
                ).textTheme.labelSmall?.copyWith(color: palette.textFaint),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: AppSpace.tight,
            runSpacing: AppSpace.tight,
            children: [
              _chip(movie.sourceId, selected: true, onTap: null),
              for (final mirror in movie.mirrors)
                _chip(
                  mirror.sourceId,
                  selected: false,
                  onTap: () => onPick(mirror),
                ),
            ],
          ),
        ],
      ),
    );
  }

  /// Một nút nguồn.
  ///
  /// Nguồn **không phát được** đeo icon riêng — quan trọng ở app phim hơn hẳn
  /// các app khác: 7/9 nguồn chỉ có metadata, đổi sang một nguồn như thế mà
  /// không báo trước thì người dùng tưởng app hỏng.
  Widget _chip(String sourceId, {required bool selected, VoidCallback? onTap}) {
    final source = SourceRegistry.byId(sourceId);
    final playable = source.capabilities.streams;
    return ChoiceChip(
      avatar: playable
          ? null
          : const Icon(Icons.info_outline_rounded, size: 14),
      tooltip: playable
          ? 'Xem phim ở ${source.label}'
          : '${source.label} chỉ có thông tin phim, chưa xem được',
      label: Text(source.label),
      selected: selected,
      onSelected: onTap == null ? (_) {} : (_) => onTap(),
    );
  }
}
