import 'package:flutter/material.dart';

import '../theme/tokens.dart';

/// Huy hiệu "N nguồn" trên thẻ phim.
///
/// Trang chủ gom mọi nguồn đang bật, mà kho phim của các nguồn chồng nhau rất
/// nhiều: cùng một phim có mặt ở nguồn phát lẫn vài nguồn metadata. Chúng được
/// gộp thành một thẻ, và huy hiệu này là chỗ duy nhất nói ra chuyện đó — bấm
/// vào thẻ, trang chi tiết cho chọn xem ở nguồn nào.
///
/// Ẩn hẳn khi chỉ có một nguồn: "1 nguồn" dán trên mọi thẻ là nhiễu, không phải
/// thông tin.
class SourceCountBadge extends StatelessWidget {
  /// Số nguồn đang có phim này (xem `Movie.sourceCount`).
  final int count;

  /// Nền mờ để đọc được khi nằm đè lên poster.
  final bool onCover;

  const SourceCountBadge({
    super.key,
    required this.count,
    this.onCover = false,
  });

  @override
  Widget build(BuildContext context) {
    if (count < 2) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final palette = context.palette;
    final fg = onCover ? Colors.white : palette.textSecondary;
    return Semantics(
      label: 'Có ở $count nguồn',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
        decoration: BoxDecoration(
          color: onCover
              ? Colors.black.withValues(alpha: 0.45)
              : theme.colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.layers_outlined, size: 11, color: fg),
            const SizedBox(width: 3),
            Text(
              '$count nguồn',
              style: theme.textTheme.labelSmall?.copyWith(
                color: fg,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
