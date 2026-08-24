import 'package:flutter/material.dart';

import '../services/api_types.dart';
import '../theme/tokens.dart';

/// Trạng thái rỗng (guide): icon + tiêu đề + mô tả + **một lối ra**.
///
/// Kiểu *chưa có gì* → kèm [action] để người dùng tạo cái đầu tiên; *không khớp
/// bộ lọc* → [EmptyView.noMatches]. Mỗi trạng thái rỗng phải nói được làm gì
/// tiếp. Màu từ token (`context.palette`), không hardcode.
class EmptyView extends StatelessWidget {
  final String message;
  final String? hint;
  final IconData icon;
  final Widget? action;
  final bool compact;

  const EmptyView({
    super.key,
    required this.message,
    this.hint,
    this.icon = Icons.inbox_outlined,
    this.action,
    this.compact = false,
  });

  /// Có dữ liệu nhưng bộ lọc không khớp — không có action, đổi bộ lọc là xong.
  const EmptyView.noMatches({super.key, this.hint})
    : message = 'Không có phim nào khớp bộ lọc.',
      icon = Icons.filter_alt_off_outlined,
      action = null,
      compact = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.section),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: compact ? 32 : 44, color: p.textFaint),
            SizedBox(height: compact ? AppSpace.normal : AppSpace.loose),
            Text(
              message,
              textAlign: TextAlign.center,
              style: compact
                  ? theme.textTheme.bodyMedium
                  : theme.textTheme.titleSmall,
            ),
            if (hint != null) ...[
              const SizedBox(height: AppSpace.tight + 2),
              Text(
                hint!,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(color: p.textFaint),
              ),
            ],
            if (action != null) ...[
              const SizedBox(height: AppSpace.loose),
              action!,
            ],
          ],
        ),
      ),
    );
  }
}

/// Lỗi kèm lối ra: câu người-đọc-hiểu + nút thử lại.
///
/// Chỉ lộ chi tiết khi lỗi là [ApiException] (message đã do backend/nguồn viết
/// cho con người); lỗi khác (parse, code…) dùng câu chung — không phơi stack/
/// internals ra màn hình.
class ErrorView extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  const ErrorView({super.key, required this.message, required this.onRetry});

  /// Rút message thân thiện từ lỗi bất kỳ — dùng cho [ErrorView] lẫn [EmptyView].
  static String friendly(Object e) =>
      e is ApiException ? e.message : 'Có lỗi xảy ra. Vui lòng thử lại sau.';

  @override
  Widget build(BuildContext context) {
    return EmptyView(
      icon: Icons.cloud_off_outlined,
      message: message,
      action: OutlinedButton.icon(
        onPressed: onRetry,
        icon: const Icon(Icons.refresh_rounded, size: AppControl.iconSize),
        label: const Text('Thử lại'),
      ),
    );
  }
}
