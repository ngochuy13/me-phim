import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../services/backup.dart';
import '../services/prefs.dart';
import '../theme/glass_card.dart';
import '../theme/tokens.dart';
import 'sync_section.dart';

/// Khối "Sao lưu & Đồng bộ": xuất dữ liệu xem ra một file JSON rồi nhập lại ở
/// máy khác. Không cần máy chủ — file tự bưng qua Zalo/Drive/USB.
///
/// Nhận [prefs] và làm việc trực tiếp với [BackupService]; gọi lại [onChanged]
/// sau khi nhập để parent (tab "Đang xem") nạp lại danh sách.
class BackupSection extends StatelessWidget {
  final Prefs prefs;
  final VoidCallback onChanged;
  const BackupSection({
    super.key,
    required this.prefs,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: GlassCard(
        padding: const EdgeInsets.all(AppSpace.loose),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Sao lưu & Đồng bộ',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _export(context),
                    icon: const Icon(Icons.upload_file_outlined, size: 18),
                    label: const Text('Xuất file'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _import(context),
                    icon: const Icon(Icons.download_outlined, size: 18),
                    label: const Text('Nhập file'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Xuất "Đang xem" và chỗ xem dở ra một file JSON; chép sang máy '
              'khác rồi Nhập là có lại. Nhập là trộn — không đè mất tiến độ. '
              'File không chứa thông tin đăng nhập.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.outline,
              ),
            ),
            // Cùng một khối vì cùng một câu hỏi của người dùng ("làm sao có
            // lại danh sách ở máy khác?") — file là cách thủ công, mã đồng bộ
            // là cách tự động.
            const Divider(height: AppSpace.section),
            SyncSection(onChanged: onChanged),
          ],
        ),
      ),
    );
  }

  /// Xuất toàn bộ dữ liệu xem ra một file JSON do người dùng chọn chỗ lưu.
  ///
  /// `file_picker` ghi bytes chỉ trên Android/iOS (`file_picker_io.dart`); trên
  /// desktop `saveFile(bytes:)` ném `UnsupportedError` (macOS) hoặc trả đường
  /// dẫn ảo chưa ghi gì (Linux/Windows). Nên desktop tự ghi bằng `dart:io`, còn
  /// mobile mới đưa `bytes` cho picker ghi — xem [file_picker_macos.dart:82].
  Future<void> _export(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final json = BackupService(prefs).exportJson();
      final now = DateTime.now();
      final bytes = Uint8List.fromList(utf8.encode(json));
      final isDesktop =
          !kIsWeb &&
          (Platform.isMacOS || Platform.isLinux || Platform.isWindows);
      // `bytes` bắt buộc trên Android/iOS — nơi picker tự ghi file. Desktop:
      // không truyền bytes, chỉ xin đường dẫn rồi tự ghi (xem doc ở trên).
      final saved = await FilePicker.platform.saveFile(
        dialogTitle: 'Lưu file sao lưu',
        fileName: BackupService.fileNameFor(now),
        bytes: isDesktop ? null : bytes,
        type: FileType.custom,
        allowedExtensions: const ['json'],
        lockParentWindow: true,
      );
      if (saved == null) return; // người dùng bấm huỷ
      if (isDesktop) await File(saved).writeAsString(json);
      messenger.showSnackBar(SnackBar(content: Text('Đã lưu sao lưu: $saved')));
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text('Không xuất được file sao lưu: $e')),
      );
    }
  }

  /// Chọn một file sao lưu rồi trộn vào dữ liệu của máy này.
  Future<void> _import(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      // `withData` để lấy bytes trên cả mobile lẫn desktop — trên Android
      // đường dẫn trả về là URI của SAF, mở bằng dart:io không chắc chắn.
      final picked = await FilePicker.platform.pickFiles(
        dialogTitle: 'Chọn file sao lưu',
        type: FileType.custom,
        allowedExtensions: const ['json'],
        withData: true,
        lockParentWindow: true,
      );
      if (picked == null || picked.files.isEmpty) return; // huỷ
      final bytes = picked.files.first.bytes;
      if (bytes == null) {
        messenger.showSnackBar(
          const SnackBar(content: Text('Không đọc được nội dung file.')),
        );
        return;
      }
      // Giải mã + kiểm định dạng TRƯỚC khi hỏi: file hỏng thì đừng bắt người
      // dùng trả lời hộp thoại rồi mới báo lỗi.
      final data = BackupService.decode(utf8.decode(bytes));
      if (!context.mounted) return;
      final restoreSettings = await _askRestoreSettings(context);
      if (restoreSettings == null) return; // huỷ

      final report = await BackupService(
        prefs,
      ).import(data, restoreSettings: restoreSettings);
      if (!context.mounted) return;
      onChanged();
      messenger.showSnackBar(SnackBar(content: Text(report.summary)));
    } on BackupFormatException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text('Không nhập được file sao lưu: $e')),
      );
    }
  }

  /// Hỏi trước khi nhập: có lấy luôn cài đặt (nguồn, bộ lọc, tốc độ) của máy
  /// kia không. Trả `null` nếu người dùng huỷ.
  ///
  /// Tách riêng vì đây là phần **đè** dữ liệu duy nhất của luồng nhập — "Đang
  /// xem" và tiến độ chỉ trộn nên không cần hỏi.
  Future<bool?> _askRestoreSettings(BuildContext context) {
    var restore = false;
    return showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setState) => AlertDialog(
          title: const Text('Nhập dữ liệu'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                '"Đang xem" và chỗ xem dở sẽ được trộn vào máy này — '
                'không mất gì đang có.',
              ),
              const SizedBox(height: 8),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: restore,
                onChanged: (v) => setState(() => restore = v ?? false),
                title: const Text('Lấy cả cài đặt'),
                subtitle: const Text(
                  'Nguồn phim, bộ lọc, tốc độ phát — sẽ đè lên máy này.',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Huỷ'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, restore),
              child: const Text('Nhập'),
            ),
          ],
        ),
      ),
    );
  }
}
