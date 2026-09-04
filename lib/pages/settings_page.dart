import 'package:flutter/material.dart';

import '../services/prefs.dart';
import '../theme/tokens.dart';
import '../utils/responsive.dart';
import '../widgets/backup_section.dart';
import 'log_page.dart';

/// Tab "Cài đặt" — **một chỗ duy nhất** cho mọi thứ không phải là xem phim.
///
/// Trước đây Sao lưu & Đồng bộ nấp trong một bottom sheet mở từ nút trên thanh
/// tiêu đề tab "Đang xem": không ai tìm ra, và cũng không giống ba app anh em.
/// Nhật ký thì chiếm hẳn một tab điều hướng cho một thứ mỗi tháng mở một lần.
///
/// Nhật ký **đẩy sang trang riêng** chứ không nhúng thành khối: log cần vùng
/// cuộn và bộ lọc của chính nó, nhét vào ListView của trang này là lồng
/// scrollable trong scrollable.
class SettingsPage extends StatelessWidget {
  final Prefs prefs;

  /// Nhập sao lưu / đồng bộ có thể trộn thêm phim -> tab "Đang xem" phải nạp
  /// lại, không thì màn hình vẫn là ảnh cũ.
  final VoidCallback onChanged;

  const SettingsPage({
    super.key,
    required this.prefs,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Cài đặt')),
      body: ContentWidth(
        maxWidth: 900,
        child: ListView(
          padding: const EdgeInsets.only(bottom: AppSpace.section),
          children: [
            BackupSection(prefs: prefs, onChanged: onChanged),
            const SizedBox(height: AppSpace.normal),
            ListTile(
              leading: const Icon(Icons.receipt_long_outlined),
              title: const Text('Nhật ký ứng dụng'),
              subtitle: Text(
                'Xem lỗi mạng và lỗi nguồn khi app chạy sai.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.outline,
                ),
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const LogPage()),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
