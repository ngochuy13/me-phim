import 'package:flutter/material.dart';

import '../theme/tokens.dart';

/// Tiêu đề một mục: title + đếm phụ + hành động bên phải.
///
/// Danh sách dài không có mốc thì mắt trôi; nhãn phụ ([trailingText]) trả lời
/// ngay "mục này có bao nhiêu" mà không phải cuộn tới cuối để đếm.
class SectionHeader extends StatelessWidget {
  final String title;
  final VoidCallback? onSeeAll;

  /// Nhãn phụ bên phải tiêu đề (vd: số lượng).
  final String? trailingText;

  /// Chữ trên nút hành động — không phải mục nào cũng là "Xem thêm"
  /// (vd: "Xoá" cho lịch sử tìm kiếm).
  final String seeAllLabel;

  const SectionHeader({
    super.key,
    required this.title,
    this.onSeeAll,
    this.trailingText,
    this.seeAllLabel = 'Xem thêm',
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(0, AppSpace.loose, 0, AppSpace.normal),
      child: Row(
        children: [
          Text(title, style: theme.textTheme.titleMedium),
          if (trailingText != null) ...[
            const SizedBox(width: AppSpace.normal),
            Text(
              trailingText!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: context.palette.textFaint,
              ),
            ),
          ],
          const Spacer(),
          if (onSeeAll != null)
            TextButton(onPressed: onSeeAll, child: Text(seeAllLabel)),
        ],
      ),
    );
  }
}
