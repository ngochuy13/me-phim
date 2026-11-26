import 'package:flutter/material.dart';

import '../models/episode.dart';
import '../theme/tokens.dart';

/// Các phần của một bộ YouTube dưới trình phát: nút "Phần sau" + danh sách
/// phần, phần đang phát được tô. Bộ chỉ một phần thì không hiện gì.
class YouTubePartsList extends StatelessWidget {
  const YouTubePartsList({
    super.key,
    required this.parts,
    required this.current,
    required this.onSelect,
  });

  final List<Episode> parts;
  final Episode current;
  final ValueChanged<Episode> onSelect;

  int get _currentAt => parts.indexWhere((p) => _same(p, current));

  Episode? get _next {
    final i = _currentAt;
    return i >= 0 && i + 1 < parts.length ? parts[i + 1] : null;
  }

  static bool _same(Episode a, Episode b) =>
      a.season == b.season && a.index == b.index;

  @override
  Widget build(BuildContext context) {
    if (parts.length < 2) return const SizedBox.shrink();
    final next = _next;
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.loose),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpace.normal,
        children: [
          if (next != null)
            FilledButton.icon(
              onPressed: () => onSelect(next),
              icon: const Icon(Icons.skip_next_rounded),
              label: Text('Phần sau · ${next.name}', maxLines: 1),
            ),
          Text('Các phần (${parts.length})', style: text.titleSmall),
          for (final p in parts)
            _PartTile(
              part: p,
              playing: _same(p, current),
              onTap: () => onSelect(p),
            ),
        ],
      ),
    );
  }
}

class _PartTile extends StatelessWidget {
  const _PartTile({
    required this.part,
    required this.playing,
    required this.onTap,
  });

  final Episode part;
  final bool playing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListTile(
      dense: true,
      selected: playing,
      selectedTileColor: scheme.primaryContainer.withValues(alpha: 0.35),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppCard.insetRadius),
      ),
      leading: Icon(
        playing ? Icons.graphic_eq_rounded : Icons.play_circle_outline_rounded,
      ),
      title: Text('${part.index}. ${part.name}'),
      onTap: playing ? null : onTap,
    );
  }
}
