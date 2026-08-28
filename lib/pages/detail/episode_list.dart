import 'package:flutter/material.dart';

import '../../models/episode.dart';
import '../../theme/tokens.dart';
import '../../widgets/pill_choice.dart';

/// Một dòng tập trong danh sách: số tập trong ô bo góc + tên + server + dấu đã
/// xem. Ô số tập đổi màu theo tiến độ nên lướt mắt là biết đã xem tới đâu.
class EpisodeTile extends StatelessWidget {
  final Episode episode;

  /// Tỉ lệ đã xem của tập (0 = chưa đụng tới, 1 = xem hết).
  final double progress;

  /// Tập sẽ mở khi bấm "Xem ngay" — viền accent để mắt bắt ngay.
  final bool isCurrent;

  final VoidCallback onTap;

  const EpisodeTile({
    super.key,
    required this.episode,
    required this.onTap,
    this.progress = 0,
    this.isCurrent = false,
  });

  bool get _done => progress >= 0.92;
  bool get _started => progress > 0 && !_done;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = context.palette;
    final name = episode.name.isEmpty ? episode.label : episode.name;
    return Semantics(
      button: true,
      label: _semanticLabel(name),
      excludeSemantics: true,
      child: ListTile(
        onTap: onTap,
        dense: true,
        selected: isCurrent,
        selectedTileColor: context.surface.accentWash,
        leading: _indexBox(theme, p),
        title: Row(
          children: [
            Flexible(
              child: Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium?.copyWith(
                  // Tập đã xem xong lùi về màu phụ: danh sách 300 tập mà dòng
                  // nào cũng đậm như nhau thì không thấy được mình đang ở đâu.
                  color: _done ? p.textFaint : null,
                  fontWeight: isCurrent ? FontWeight.w700 : null,
                ),
              ),
            ),
            if (episode.serverName.isNotEmpty) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(
                  color: p.cardBg,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  episode.serverName,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: p.textSecondary,
                  ),
                ),
              ),
            ],
          ],
        ),
        subtitle: _started
            ? Padding(
                padding: const EdgeInsets.only(top: 6),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(2),
                  child: LinearProgressIndicator(value: progress, minHeight: 3),
                ),
              )
            : null,
        trailing: _done
            ? Icon(Icons.check_circle, size: 18, color: p.online)
            : Icon(Icons.chevron_right, size: 18, color: p.textFaint),
      ),
    );
  }

  Widget _indexBox(ThemeData theme, AppPalette p) {
    return Container(
      width: 36,
      height: 36,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: _done
            ? p.accentWash
            : (theme.brightness == Brightness.dark
                  ? const Color(0x14FFFFFF)
                  : const Color(0x0D000000)),
        borderRadius: BorderRadius.circular(10),
        border: isCurrent
            ? Border.all(color: p.accentOnSurface, width: 1.5)
            : null,
      ),
      child: Text(
        '${episode.index}',
        style: theme.textTheme.labelSmall?.copyWith(
          fontWeight: FontWeight.w700,
          color: _done ? p.accentOnSurface : p.textPrimary,
        ),
      ),
    );
  }

  String _semanticLabel(String name) {
    final parts = <String>[
      name,
      if (episode.serverName.isNotEmpty) 'máy chủ ${episode.serverName}',
      if (_done)
        'đã xem xong'
      else if (_started)
        'đang xem ${(progress * 100).round()} phần trăm',
      if (isCurrent) 'tập đang mở khi bấm Xem ngay',
    ];
    return parts.join(', ');
  }
}

/// Thanh công cụ của danh sách tập: lọc theo máy chủ, đảo thứ tự, nhảy tới tập.
///
/// Bộ dài vài trăm tập mà chỉ có một danh sách trơn thì muốn xem tập 217 phải
/// cuộn thật — đây là lối tắt.
class EpisodeToolbar extends StatefulWidget {
  /// Tên các máy chủ có trong danh sách (rỗng/1 phần tử thì không hiện pill).
  final List<String> servers;

  /// Máy chủ đang lọc; `null` = tất cả.
  final String? server;
  final ValueChanged<String?> onServer;

  final bool descending;
  final VoidCallback onToggleOrder;

  final String query;
  final ValueChanged<String> onQuery;

  /// Danh sách ngắn thì ẩn ô tìm + nút đảo thứ tự — nhìn hết trong một màn rồi.
  final bool showTools;

  const EpisodeToolbar({
    super.key,
    required this.servers,
    required this.server,
    required this.onServer,
    required this.descending,
    required this.onToggleOrder,
    required this.query,
    required this.onQuery,
    required this.showTools,
  });

  @override
  State<EpisodeToolbar> createState() => _EpisodeToolbarState();
}

class _EpisodeToolbarState extends State<EpisodeToolbar> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.query,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final multiServer = widget.servers.length > 1;
    if (!widget.showTools && !multiServer) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (multiServer)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpace.normal),
            child: PillBar(
              children: [
                PillChoice(
                  label: 'Tất cả',
                  selected: widget.server == null,
                  onTap: () => widget.onServer(null),
                ),
                for (final s in widget.servers)
                  PillChoice(
                    label: s,
                    selected: widget.server == s,
                    onTap: () => widget.onServer(s),
                  ),
              ],
            ),
          ),
        if (widget.showTools)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.loose),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _controller,
                    onChanged: widget.onQuery,
                    textInputAction: TextInputAction.search,
                    decoration: InputDecoration(
                      isDense: true,
                      hintText: 'Nhảy tới tập…',
                      prefixIcon: const Icon(Icons.search, size: 18),
                      suffixIcon: widget.query.isEmpty
                          ? null
                          : IconButton(
                              tooltip: 'Xoá',
                              icon: const Icon(Icons.close, size: 18),
                              onPressed: () {
                                _controller.clear();
                                widget.onQuery('');
                              },
                            ),
                    ),
                  ),
                ),
                const SizedBox(width: AppSpace.normal),
                IconButton.filledTonal(
                  onPressed: widget.onToggleOrder,
                  tooltip: widget.descending
                      ? 'Đang xếp tập mới nhất trước'
                      : 'Đang xếp tập cũ nhất trước',
                  icon: Icon(
                    widget.descending
                        ? Icons.arrow_downward_rounded
                        : Icons.arrow_upward_rounded,
                    size: 18,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
