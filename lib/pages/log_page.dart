import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/app_log.dart';
import '../theme/tokens.dart';
import '../utils/responsive.dart';
import '../widgets/pill_choice.dart';
import '../widgets/status_views.dart';

/// Tab "Log": nhật ký chạy của toàn app, theo dõi request API, đổi nguồn,
/// resolve link phát và lưu tiến độ — đặc biệt hữu ích lúc một nguồn lỗi.
///
/// Render theo `AppLog.instance.revision` nên ghi nhận được ngay mỗi dòng mới
/// (không cần bấm làm mới). Mới nhất ở trên, có bộ lọc mức + nút xoá.
class LogPage extends StatefulWidget {
  const LogPage({super.key});

  @override
  State<LogPage> createState() => _LogPageState();
}

class _LogPageState extends State<LogPage> {
  /// `null` = hiện tất cả; khác đi chỉ hiện mức đó.
  AppLogLevel? _filter;

  @override
  Widget build(BuildContext context) {
    // Bọc cả màn trong listener chứ không chỉ danh sách: nút "Xoá"/"Chép" bật
    // tắt theo việc log có rỗng hay không, đọc ngoài listener là nó đứng hình
    // ở trạng thái lúc mở tab.
    return ValueListenableBuilder<int>(
      valueListenable: AppLog.instance.revision,
      builder: (context, _, _) {
        final entries = AppLog.instance.entries;
        final items = _filter == null
            ? entries
            : entries.where((e) => e.level == _filter).toList();
        return Scaffold(
          appBar: AppBar(
            title: const Text('Nhật ký'),
            actions: [
              IconButton(
                tooltip: 'Chép nhật ký',
                icon: const Icon(Icons.copy_all_outlined),
                onPressed: items.isEmpty ? null : () => _copyAll(items),
              ),
              IconButton(
                tooltip: 'Xoá nhật ký',
                icon: const Icon(Icons.delete_sweep_outlined),
                onPressed: entries.isEmpty ? null : _confirmClear,
              ),
            ],
          ),
          body: ContentWidth(
            maxWidth: 900,
            child: Column(
              children: [
                _filterBar(entries),
                const Divider(height: 1),
                Expanded(child: _logList(items, entries.isEmpty)),
              ],
            ),
          ),
        );
      },
    );
  }

  /// Pill kèm số dòng của từng mức: lúc một nguồn hỏng, con số cạnh "Error" là
  /// thứ đầu tiên mắt tìm — không phải bấm từng mức xem có gì trong đó không.
  Widget _filterBar(List<AppLogEntry> entries) {
    int count(AppLogLevel? level) => level == null
        ? entries.length
        : entries.where((e) => e.level == level).length;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.tight),
      child: PillBar(
        children: [
          for (final level in <AppLogLevel?>[null, ...AppLogLevel.values])
            PillChoice(
              label: count(level) == 0
                  ? _name(level)
                  : '${_name(level)} (${count(level)})',
              selected: _filter == level,
              onTap: () => setState(() => _filter = level),
            ),
        ],
      ),
    );
  }

  Widget _logList(List<AppLogEntry> items, bool allEmpty) {
    if (items.isEmpty) {
      if (allEmpty) {
        return const EmptyView(
          icon: Icons.receipt_long_outlined,
          message: 'Chưa có nhật ký nào',
          hint: 'Mở một phim hoặc đổi nguồn rồi quay lại đây.',
        );
      }
      return EmptyView(
        icon: Icons.filter_alt_off_outlined,
        message: 'Không có dòng "${_name(_filter)}"',
        action: FilledButton.tonal(
          onPressed: () => setState(() => _filter = null),
          child: const Text('Xem tất cả'),
        ),
      );
    }
    // Mới nhất ở trên cùng.
    return ListView.builder(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.tight),
      itemCount: items.length,
      itemBuilder: (context, i) => _LogRow(
        entry: items[items.length - 1 - i],
        onCopy: () => _copyLine(items[items.length - 1 - i]),
      ),
    );
  }

  Future<void> _copyAll(List<AppLogEntry> items) async {
    final text = items.map(_format).join('\n');
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    _toast('Đã chép ${items.length} dòng nhật ký.');
  }

  Future<void> _copyLine(AppLogEntry entry) async {
    await Clipboard.setData(ClipboardData(text: _format(entry)));
    if (!mounted) return;
    _toast('Đã chép dòng nhật ký.');
  }

  String _format(AppLogEntry e) =>
      '${e.timeLabel} [${_name(e.level)}] ${e.tag}: ${e.message}';

  /// Xoá là mất sạch dấu vết của lỗi vừa xảy ra — hỏi lại một câu.
  Future<void> _confirmClear() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Xoá nhật ký?'),
        content: const Text(
          'Toàn bộ dòng nhật ký sẽ mất. Nếu đang lần một lỗi thì chép lại '
          'trước khi xoá.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Huỷ'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Xoá'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    AppLog.instance.clear();
    _toast('Đã xoá nhật ký.');
  }

  void _toast(String message) => ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(message)));

  String _name(AppLogLevel? level) => switch (level) {
    null => 'Tất cả',
    AppLogLevel.info => 'Info',
    AppLogLevel.success => 'OK',
    AppLogLevel.warn => 'Warning',
    AppLogLevel.error => 'Error',
  };
}

/// Một dòng nhật ký: thời gian bên trái, chấm màu theo mức, tag + nội dung.
///
/// Bấm để chép — dòng lỗi thường phải dán đi chỗ khác mới hỏi được ai.
class _LogRow extends StatelessWidget {
  final AppLogEntry entry;
  final VoidCallback onCopy;
  const _LogRow({required this.entry, required this.onCopy});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = context.palette;
    final color = switch (entry.level) {
      AppLogLevel.info => palette.textFaint,
      AppLogLevel.success => palette.online,
      AppLogLevel.warn => palette.warn,
      AppLogLevel.error => theme.colorScheme.error,
    };
    return Semantics(
      button: true,
      label: '${entry.timeLabel}, ${entry.tag}, ${entry.message}. Bấm để chép.',
      excludeSemantics: true,
      child: InkWell(
        onTap: onCopy,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpace.loose,
            vertical: 6,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                entry.timeLabel,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: palette.textFaint,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(width: 10),
              Padding(
                padding: const EdgeInsets.only(top: 5),
                child: Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
              const SizedBox(width: AppSpace.normal),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      entry.tag,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: color,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(entry.message, style: theme.textTheme.bodySmall),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
