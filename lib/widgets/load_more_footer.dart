import 'package:flutter/material.dart';

/// Footer phân trang dùng chung cho cuối danh sách (home / search / episodes).
///
/// - Đang tải thêm: spinner nhỏ.
/// - Hết danh sách: nhãn nhẹ "— Đã hết —".
/// - Còn nữa mà chưa tải (vd tải trang sau thất bại): nút "Tải thêm" để thử lại.
///
/// Là widget thuần — parent quyết khi nào gọi load tiếp, footer chỉ render.
class LoadMoreFooter extends StatelessWidget {
  final bool loading;
  final bool hasMore;
  final VoidCallback? onLoadMore;

  /// Số mục đã nạp để hiện cạnh "Đã hết" (vd "Đã hết 40 phim").
  final int? total;

  /// Nhãn danh từ cho câu "Đã hết N …" (vd "phim", "tập").
  final String unitLabel;

  const LoadMoreFooter({
    super.key,
    required this.loading,
    required this.hasMore,
    this.onLoadMore,
    this.total,
    this.unitLabel = 'mục',
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    // Đang tải: spinner cố chiều cao ổn định để không làm nhảy layout.
    if (loading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 20),
        child: Center(
          child: SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(strokeWidth: 2.5),
          ),
        ),
      );
    }

    // Hết: nhãn "Đã hết". Có tổng thì ghi rõ số lượng.
    if (!hasMore) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 20),
        child: Center(
          child: Text(
            total != null && total! > 0
                ? '— Đã hết $total $unitLabel —'
                : '— Đã hết —',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.outline,
            ),
          ),
        ),
      );
    }

    // Còn nữa nhưng chưa tải: nút "Tải thêm" (khi parent muốn load-on-demand).
    if (onLoadMore != null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Center(
          child: TextButton.icon(
            onPressed: onLoadMore,
            icon: const Icon(Icons.expand_more, size: 20),
            label: const Text('Tải thêm'),
          ),
        ),
      );
    }

    return const SizedBox.shrink();
  }
}
