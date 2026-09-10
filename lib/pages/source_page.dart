import 'package:flutter/material.dart';

import '../services/movie_api.dart';
import '../services/prefs.dart';
import '../services/sync/sync_service.dart';
import '../theme/glass_card.dart';
import '../theme/tokens.dart';
import '../utils/responsive.dart';

/// Tab "Nguồn phim" — liệt kê thẳng từ danh bạ. Màn này làm **hai việc tách
/// bạch**:
///
/// * **Chọn nguồn** (bấm vào dòng): nguồn ưu tiên khi một phim có mặt ở nhiều
///   nguồn — bản của nó đứng làm đại diện cho thẻ gộp, miễn là nó phát được.
///   Trang chủ **không** còn phụ thuộc lựa chọn này.
/// * **Tắt / bật nguồn** (nút bên phải): nguồn tắt thì không góp phim vào trang
///   chủ lẫn tìm kiếm nữa. Đây mới là thứ đổi nội dung người dùng thấy.
class SourcePage extends StatefulWidget {
  final MovieApi api;
  final Prefs prefs;
  const SourcePage({super.key, required this.api, required this.prefs});

  @override
  State<SourcePage> createState() => _SourcePageState();
}

class _SourcePageState extends State<SourcePage> {
  /// Đọc thẳng từ [Prefs] mỗi lần dựng, không giữ bản chép: một lượt nhập file
  /// sao lưu có thể đổi danh sách này trong lúc màn Nguồn vẫn đang sống trong
  /// tab, bản chép sẽ ở lại với dữ liệu cũ.
  Set<String> get _hidden => widget.prefs.hiddenSources;

  /// Mở nhóm đã giấu ra xem — chỉ trong phiên này, không lưu.
  bool _showHidden = false;

  /// Nguồn đang dùng không bao giờ tính là đã giấu: giấu nó xong là dòng đang
  /// chọn biến mất và hết đường đổi sang nguồn khác.
  bool _isHidden(MovieSource s) =>
      s.id != widget.api.source.id && _hidden.contains(s.id);

  Future<void> _setHidden(MovieSource s, bool hidden) async {
    final changed = await widget.prefs.setSourceHidden(s.id, hidden);
    if (!changed) return;
    // Nguồn chết là chết ở mọi máy -> đẩy danh sách ẩn sang máy khác.
    SyncService.instance.schedule();
    if (!mounted) return;
    setState(() {});
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            hidden
                ? 'Đã tắt ${s.label} — trang chủ không lấy phim ở đây nữa.'
                : 'Đã bật lại ${s.label}.',
          ),
          // Bấm nhầm nút mắt là chuyện thường — lối về phải nằm ngay đó.
          action: SnackBarAction(
            label: 'Hoàn tác',
            onPressed: () => _setHidden(s, !hidden),
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final sources = widget.api.sources;
    final hiddenCount = sources.where(_isHidden).length;
    final gutter = Breakpoints.isWide(context)
        ? AppSpace.section
        : AppSpace.loose;
    return Scaffold(
      appBar: AppBar(title: const Text('Nguồn phim')),
      body: ContentWidth(
        maxWidth: 720,
        // Cờ sức khoẻ đổi khi một lệnh gọi API hỏng — không nghe thì huy hiệu
        // đứng nguyên màu xanh trong lúc nguồn đã chết.
        child: ValueListenableBuilder<bool>(
          valueListenable: widget.api.sourceHealthy,
          builder: (context, healthy, _) => ListView(
            padding: EdgeInsets.fromLTRB(
              gutter,
              AppSpace.normal,
              gutter,
              AppSpace.section,
            ),
            children: [
              _hint(),
              if (hiddenCount > 0) _hiddenBar(hiddenCount),
              for (final s in sources)
                if (_showHidden || !_isHidden(s))
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpace.normal),
                    child: Opacity(
                      // Nguồn đã giấu vẫn đọc được nhưng phải nhìn ra ngay là
                      // khác nhóm.
                      opacity: _isHidden(s) ? 0.6 : 1,
                      child: Row(
                        children: [
                          Expanded(
                            child: _SourceRow(
                              source: s,
                              selected: s.id == widget.api.source.id,
                              hidden: _isHidden(s),
                              healthy: healthy,
                              onTap: _isHidden(s) ? null : () => _select(s.id),
                            ),
                          ),
                          // Nút mắt nằm NGOÀI thẻ: thẻ bọc trong `Semantics`
                          // `excludeSemantics: true` nên nút đặt bên trong sẽ
                          // mất hết nhãn với trình đọc màn hình.
                          if (s.id != widget.api.source.id) ...[
                            const SizedBox(width: AppSpace.tight),
                            IconButton(
                              tooltip: _isHidden(s)
                                  ? 'Bật lại — lấy phim từ nguồn này'
                                  : 'Tắt — bỏ nguồn này khỏi trang chủ và tìm kiếm',
                              icon: Icon(
                                _isHidden(s)
                                    ? Icons.visibility_outlined
                                    : Icons.visibility_off_outlined,
                                size: 20,
                              ),
                              color: context.palette.textFaint,
                              visualDensity: VisualDensity.compact,
                              onPressed: () => _setHidden(s, !_isHidden(s)),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
            ],
          ),
        ),
      ),
    );
  }

  /// Thanh nhắc còn nguồn đang giấu — không có nó thì nguồn giấu rồi coi như
  /// mất hẳn, không còn chỗ nào hiện lại.
  Widget _hiddenBar(int count) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpace.normal),
    child: Row(
      children: [
        Icon(
          Icons.visibility_off_outlined,
          size: 18,
          color: context.palette.textFaint,
        ),
        const SizedBox(width: AppSpace.tight),
        Expanded(
          child: Text(
            'Đang tắt $count nguồn',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: context.palette.textFaint),
          ),
        ),
        TextButton(
          onPressed: () => setState(() => _showHidden = !_showHidden),
          child: Text(_showHidden ? 'Thu lại' : 'Xem'),
        ),
      ],
    ),
  );

  Widget _hint() => Padding(
    padding: const EdgeInsets.only(bottom: AppSpace.normal),
    child: Text(
      'Mỗi nguồn có kho phim riêng. Đổi nguồn không mất danh sách "Đang xem" '
      '— tiến độ lưu theo từng nguồn.',
      style: Theme.of(
        context,
      ).textTheme.bodySmall?.copyWith(color: context.palette.textSecondary),
    ),
  );

  void _select(String? id) {
    if (id == null) return;
    final source = widget.api.sourceById(id);
    if (source == null || source.id == widget.api.source.id) return;
    widget.api.switchSource(source);
    widget.prefs.saveSource(source);
    // Đổi nguồn làm cả app nạp lại: nói rõ đã đổi sang đâu, nếu không thì màn
    // này im lặng còn tab kia thì tự nhiên đổi hết phim.
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Đang dùng nguồn "${source.label}".')),
    );
    setState(() {});
  }
}

/// Một nguồn trong danh sách — thẻ bấm được, có dấu chọn và cờ sức khoẻ.
class _SourceRow extends StatelessWidget {
  final MovieSource source;
  final bool selected;

  /// Nguồn đã tắt: hiện mờ, không bấm được, host có tiền tố "Đã tắt ·".
  final bool hidden;

  /// Chỉ có nghĩa với nguồn **đang chọn** — các nguồn khác chưa gọi lần nào thì
  /// không có gì để nói về sức khoẻ của chúng.
  final bool healthy;

  final VoidCallback? onTap;

  const _SourceRow({
    required this.source,
    required this.selected,
    required this.hidden,
    required this.healthy,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = context.palette;
    final live = selected && healthy;
    final down = selected && !healthy;
    return Semantics(
      button: true,
      selected: selected,
      label: [
        source.label,
        source.description,
        if (hidden) 'đã ẩn khỏi danh sách',
        if (live) 'đang dùng, kết nối tốt',
        if (down) 'đang dùng, nguồn đang lỗi',
      ].join(', '),
      excludeSemantics: true,
      child: GlassCard(
        onTap: onTap,
        padding: const EdgeInsets.all(AppSpace.loose),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              hidden
                  ? Icons.visibility_off_outlined
                  : live
                  ? Icons.cloud_done_outlined
                  : down
                  ? Icons.cloud_off_outlined
                  : Icons.storage_outlined,
              color: live
                  ? p.online
                  : down
                  ? p.warn
                  : p.textFaint,
            ),
            const SizedBox(width: AppSpace.loose),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          source.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      if (down) ...[
                        const SizedBox(width: AppSpace.normal),
                        Text(
                          'đang lỗi',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: p.warn,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    source.description,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: p.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    hidden ? 'Đã tắt · ${source.host}' : source.host,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: p.textFaint,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppSpace.normal),
            // Dấu chọn thay cho Radio: cả hàng đã bấm được nên nút radio chỉ là
            // một đích bấm thứ hai làm cùng một việc.
            Icon(
              selected
                  ? Icons.radio_button_checked
                  : Icons.radio_button_unchecked,
              color: selected ? p.accentOnSurface : p.textFaint,
              size: 20,
            ),
          ],
        ),
      ),
    );
  }
}
