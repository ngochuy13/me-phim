import 'package:flutter/material.dart';

import '../services/app_log.dart';
import '../theme/tokens.dart';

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
    return Scaffold(
      appBar: AppBar(
        title: const Text('Nhật ký'),
        actions: [
          IconButton(
            tooltip: 'Xoá nhật ký',
            icon: const Icon(Icons.delete_sweep_outlined),
            onPressed: AppLog.instance.isEmpty ? null : AppLog.instance.clear,
          ),
        ],
      ),
      body: Column(
        children: [
          _filterBar(),
          const Divider(height: 1),
          Expanded(child: _logList()),
        ],
      ),
    );
  }

  Widget _filterBar() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      child: Row(
        children: [
          for (final level in [null, ...AppLogLevel.values])
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: _chip(
                label: switch (level) {
                  null => 'Tất cả',
                  AppLogLevel.info => 'Info',
                  AppLogLevel.success => 'OK',
                  AppLogLevel.warn => 'Warning',
                  AppLogLevel.error => 'Error',
                },
                selected: _filter == level,
                onTap: () => setState(() => _filter = level),
              ),
            ),
        ],
      ),
    );
  }

  Widget _chip({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final palette = context.palette;
    return FilterChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onTap(),
      visualDensity: VisualDensity.compact,
      labelStyle: TextStyle(
        fontSize: AppControl.pillFontSize,
        fontWeight: AppControl.fontWeight,
        color: selected ? Colors.white : palette.textSecondary,
      ),
      backgroundColor: palette.cardBg,
      selectedColor: palette.accent,
      checkmarkColor: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppControl.pillRadius),
        side: BorderSide.none,
      ),
    );
  }

  Widget _logList() {
    final filter = _filter;
    return ValueListenableBuilder<int>(
      valueListenable: AppLog.instance.revision,
      builder: (context, _, _) {
        final entries = AppLog.instance.entries;
        final items = filter == null
            ? entries
            : entries.where((e) => e.level == filter).toList();
        if (items.isEmpty) {
          return Center(
            child: Text(
              filter == null ? 'Chưa có nhật ký.' : 'Không có dòng "$_filterName".',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: context.palette.textFaint,
                  ),
            ),
          );
        }
        // Mới nhất ở trên cùng.
        return ListView.builder(
          padding: const EdgeInsets.symmetric(vertical: 4),
          itemCount: items.length,
          itemBuilder: (context, i) => _LogRow(entry: items[items.length - 1 - i]),
        );
      },
    );
  }

  String get _filterName => switch (_filter) {
    AppLogLevel.info => 'Info',
    AppLogLevel.success => 'OK',
    AppLogLevel.warn => 'Warning',
    AppLogLevel.error => 'Error',
    null => '',
  };
}

/// Một dòng nhật ký: thời gian bên trái, chấm màu theo mức, tag + nội dung.
class _LogRow extends StatelessWidget {
  final AppLogEntry entry;
  const _LogRow({required this.entry});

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
    return InkWell(
      onTap: null,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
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
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
            ),
            const SizedBox(width: 8),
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
                  Text(
                    entry.message,
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
