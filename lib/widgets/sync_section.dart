import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/sync/sync_code.dart';
import '../services/sync/sync_service.dart';
import '../theme/tokens.dart';

/// Khối "Đồng bộ nhiều máy": bật bằng một mã, mọi máy gõ cùng mã là chung danh
/// sách đang xem. Không có backend riêng — dữ liệu nằm mã hoá trên Firestore.
///
/// Tự giữ trạng thái bận vì mọi nút ở đây đều gọi mạng, còn kết quả thì phải
/// báo lại bằng snackbar chứ không đổi gì trên chính khối này.
class SyncSection extends StatefulWidget {
  /// Gọi sau khi một lượt đồng bộ kéo được dữ liệu về — parent nạp lại danh
  /// sách, không thì màn hình vẫn là ảnh cũ.
  final VoidCallback onChanged;

  const SyncSection({super.key, required this.onChanged});

  @override
  State<SyncSection> createState() => _SyncSectionState();
}

class _SyncSectionState extends State<SyncSection> {
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final sync = SyncService.instance;
    return ValueListenableBuilder<SyncStatus>(
      valueListenable: sync.status,
      builder: (context, status, _) {
        final code = sync.code;
        final running = _busy || status.busy;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Đồng bộ nhiều máy',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 10),
            if (code == null)
              _off(running)
            else
              ..._on(theme, code, status, running),
            const SizedBox(height: 8),
            Text(
              code == null
                  ? 'Bật ở máy này để lấy một mã đồng bộ, rồi gõ đúng mã đó ở '
                        'máy khác. Danh sách đang xem và chỗ xem dở tự khớp '
                        'giữa các máy. Dữ liệu được mã hoá bằng chính mã đó — '
                        'không có mã thì không ai đọc được, kể cả chỗ lưu.'
                  : 'Giữ mã này cẩn thận: mất mã là mất đường vào dữ liệu đã '
                        'đồng bộ, và ai có mã cũng xem được danh sách của bạn.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.outline,
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _off(bool running) => Row(
    children: [
      Expanded(
        child: FilledButton.icon(
          onPressed: running ? null : _enable,
          icon: const Icon(Icons.cloud_sync_outlined, size: 18),
          label: const Text('Bật đồng bộ'),
        ),
      ),
      const SizedBox(width: 8),
      Expanded(
        child: OutlinedButton.icon(
          onPressed: running ? null : _join,
          icon: const Icon(Icons.login_outlined, size: 18),
          label: const Text('Nhập mã có sẵn'),
        ),
      ),
    ],
  );

  List<Widget> _on(
    ThemeData theme,
    SyncCode code,
    SyncStatus status,
    bool running,
  ) => [
    // Mã hiện to, bấm là chép — máy sau cần gõ lại đúng chuỗi này.
    InkWell(
      onTap: () => _copy(code),
      borderRadius: BorderRadius.circular(AppCard.insetRadius),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(AppCard.insetRadius),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                code.pretty,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontFamily: 'monospace',
                  letterSpacing: 1.2,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Icon(
              Icons.copy_outlined,
              size: 18,
              color: theme.colorScheme.outline,
            ),
          ],
        ),
      ),
    ),
    const SizedBox(height: 8),
    Row(
      children: [
        Expanded(
          child: FilledButton.tonalIcon(
            onPressed: running ? null : _syncNow,
            icon: running
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.sync, size: 18),
            label: Text(running ? 'Đang đồng bộ...' : 'Đồng bộ ngay'),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: OutlinedButton.icon(
            onPressed: running ? null : _disable,
            icon: const Icon(Icons.link_off, size: 18),
            label: const Text('Tắt'),
          ),
        ),
      ],
    ),
    const SizedBox(height: 6),
    Text(
      _statusLine(status),
      style: theme.textTheme.bodySmall?.copyWith(
        color: status.phase == SyncPhase.error
            ? theme.colorScheme.error
            : theme.colorScheme.outline,
      ),
    ),
  ];

  // ----- Thao tác -----

  Future<void> _copy(SyncCode code) async {
    final messenger = ScaffoldMessenger.of(context);
    await Clipboard.setData(ClipboardData(text: code.pretty));
    messenger.showSnackBar(
      const SnackBar(content: Text('Đã chép mã đồng bộ.')),
    );
  }

  /// Máy đầu tiên: sinh mã mới rồi chạy luôn một lượt để đẩy dữ liệu lên.
  Future<void> _enable() => _run(
    () => SyncService.instance.enableWith(SyncCode.generate()),
    done: (r) => 'Đã bật đồng bộ. ${r.summary}',
  );

  /// Máy sau: gõ lại mã của máy đầu.
  Future<void> _join() async {
    final code = await askSyncCode(context);
    if (!mounted || code == null) return;
    await _run(
      () => SyncService.instance.enableWith(code),
      done: (r) => 'Đã kết nối. ${r.summary}',
    );
  }

  Future<void> _syncNow() =>
      _run(SyncService.instance.syncNow, done: (r) => r.summary);

  Future<void> _disable() async {
    if (await askDisableSync(context) != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    await SyncService.instance.disable();
    messenger.showSnackBar(
      const SnackBar(content: Text('Đã tắt đồng bộ trên máy này.')),
    );
  }

  /// Vỏ chung cho mọi thao tác đồng bộ: khoá nút, chạy, báo kết quả.
  Future<void> _run(
    Future<SyncResult> Function() action, {
    required String Function(SyncResult) done,
  }) async {
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final result = await action();
      messenger.showSnackBar(SnackBar(content: Text(done(result))));
      // Đồng bộ có thể trộn thêm phim vào danh sách -> parent phải nạp lại.
      if (!result.pulled.isEmpty) widget.onChanged();
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(SyncService.describe(e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  static String _statusLine(SyncStatus status) {
    if (status.phase == SyncPhase.error) return status.message;
    final at = status.lastSyncAt;
    if (at == null) return 'Chưa đồng bộ lần nào.';
    return 'Đồng bộ lần cuối: ${_when(at)}.';
  }

  static String _when(DateTime at) {
    final gap = DateTime.now().difference(at);
    if (gap.inMinutes < 1) return 'vừa xong';
    if (gap.inHours < 1) return '${gap.inMinutes} phút trước';
    if (gap.inDays < 1) return '${gap.inHours} giờ trước';
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(at.day)}/${two(at.month)} ${two(at.hour)}:${two(at.minute)}';
  }
}

/// Hỏi mã đồng bộ của máy kia. Trả `null` nếu huỷ.
///
/// Kiểm mã ngay khi gõ (chứ không đợi bấm nút) vì gõ sai một ký tự là trỏ sang
/// một document hoàn toàn khác — im lặng tạo ra danh sách trống thay vì báo lỗi
/// sẽ khiến người dùng tưởng đồng bộ hỏng.
Future<SyncCode?> askSyncCode(BuildContext context) {
  final controller = TextEditingController();
  return showDialog<SyncCode>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (dialogContext, setState) {
        final parsed = SyncCode.tryParse(controller.text);
        return AlertDialog(
          title: const Text('Nhập mã đồng bộ'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Mở app ở máy đã bật đồng bộ, chép mã ở đó rồi gõ vào đây.',
              ),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                autofocus: true,
                autocorrect: false,
                textCapitalization: TextCapitalization.characters,
                style: const TextStyle(
                  fontFamily: 'monospace',
                  letterSpacing: 1.2,
                ),
                decoration: const InputDecoration(
                  hintText: 'XXXX-XXXX-XXXX-XXXX-XXXX',
                  border: OutlineInputBorder(),
                ),
                onChanged: (_) => setState(() {}),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Huỷ'),
            ),
            FilledButton(
              onPressed: parsed == null
                  ? null
                  : () => Navigator.pop(dialogContext, parsed),
              child: const Text('Kết nối'),
            ),
          ],
        );
      },
    ),
  );
}

/// Xác nhận trước khi tắt đồng bộ — nói rõ cái gì mất, cái gì không.
Future<bool?> askDisableSync(BuildContext context) => showDialog<bool>(
  context: context,
  builder: (dialogContext) => AlertDialog(
    title: const Text('Tắt đồng bộ?'),
    content: const Text(
      'Máy này sẽ quên mã đồng bộ. Danh sách đang xem và tiến độ trên máy vẫn '
      'còn nguyên, dữ liệu trên mạng cũng không bị xoá — gõ lại đúng mã là kết '
      'nối lại được.',
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(dialogContext),
        child: const Text('Huỷ'),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(dialogContext, true),
        child: const Text('Tắt'),
      ),
    ],
  ),
);
