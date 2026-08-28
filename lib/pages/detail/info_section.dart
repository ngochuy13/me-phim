import 'package:flutter/material.dart';

import '../../models/movie.dart';
import '../../theme/tokens.dart';
import '../../widgets/skeleton.dart';

/// Phần thông tin: chất lượng/ngôn ngữ, thể loại, tóm tắt (gấp mở), meta.
class DetailInfoSection extends StatelessWidget {
  final Movie movie;
  final bool loading;
  final String? detailError;
  final VoidCallback onRetryDetail;

  /// Bấm một thể loại -> mở danh sách phim cùng thể loại. `null` thì chip chỉ
  /// là nhãn.
  final ValueChanged<String>? onGenreTap;

  const DetailInfoSection({
    super.key,
    required this.movie,
    required this.loading,
    required this.detailError,
    required this.onRetryDetail,
    this.onGenreTap,
  });

  @override
  Widget build(BuildContext context) {
    if (loading) return const DetailHeroSkeleton();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (detailError != null)
            _ErrorBanner(message: detailError!, onRetry: onRetryDetail),
          _MetaRow(movie: movie),
          if (movie.genres.isNotEmpty) ...[
            const SizedBox(height: 14),
            _Genres(genres: movie.genres, onTap: onGenreTap),
          ],
          if (movie.description.isNotEmpty) ...[
            const SizedBox(height: 4),
            _Synopsis(description: movie.description),
          ],
        ],
      ),
    );
  }
}

/// Banner nhẹ báo lỗi tải chi tiết — số liệu đang hiện có thể là bản cũ từ danh
/// sách. Có nút thử lại; ẩn khi tải lại thành công.
class _ErrorBanner extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  const _ErrorBanner({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: scheme.errorContainer.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(AppControl.radius),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          children: [
            Icon(
              Icons.cloud_off_rounded,
              size: 18,
              color: scheme.onErrorContainer,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Không tải được chi tiết: $message',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onErrorContainer,
                ),
              ),
            ),
            TextButton(onPressed: onRetry, child: const Text('Thử lại')),
          ],
        ),
      ),
    );
  }
}

/// Dòng chất lượng · năm · ngôn ngữ · danh sách quốc gia.
class _MetaRow extends StatelessWidget {
  final Movie movie;
  const _MetaRow({required this.movie});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final theme = Theme.of(context);
    final tags = <String>[
      if (movie.quality.isNotEmpty) movie.quality,
      if (movie.yearLabel.isNotEmpty) movie.yearLabel,
      if (movie.lang.isNotEmpty) movie.lang,
      ...movie.countries,
    ];
    if (tags.isEmpty) return const SizedBox.shrink();
    return Semantics(
      label: tags.join(', '),
      excludeSemantics: true,
      child: Wrap(
        spacing: 12,
        runSpacing: 6,
        children: [
          for (final t in tags)
            Text(
              t,
              style: theme.textTheme.bodySmall?.copyWith(
                color: p.textSecondary,
              ),
            ),
        ],
      ),
    );
  }
}

class _Genres extends StatelessWidget {
  final List<String> genres;
  final ValueChanged<String>? onTap;
  const _Genres({required this.genres, this.onTap});

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final g in genres)
          // ActionChip khi bấm được: Chip thường không có ripple nên trông như
          // nhãn chết, người dùng không biết là bấm được.
          if (onTap == null)
            Chip(
              label: Text(g),
              visualDensity: VisualDensity.compact,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            )
          else
            ActionChip(
              label: Text(g),
              tooltip: 'Xem phim thể loại $g',
              onPressed: () => onTap!(g),
              visualDensity: VisualDensity.compact,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
      ],
    );
  }
}

/// Tóm tắt gấp mở — AnimatedSize cho mượt, không nhảy cache khi parent rebuild.
class _Synopsis extends StatefulWidget {
  final String description;
  const _Synopsis({required this.description});

  @override
  State<_Synopsis> createState() => _SynopsisState();
}

class _SynopsisState extends State<_Synopsis> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final text = widget.description.trim();
    if (text.isEmpty) return const SizedBox.shrink();
    final style = theme.textTheme.bodyMedium?.copyWith(height: 1.6);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Giới thiệu',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        AnimatedSize(
          duration: AppMotion.swap,
          alignment: Alignment.topCenter,
          child: Text(
            text,
            maxLines: _expanded ? null : 4,
            overflow: _expanded ? null : TextOverflow.ellipsis,
            style: style,
          ),
        ),
        // Chỉ hiện nút khi nội dung thực sự dài hơn 4 dòng.
        LayoutBuilder(
          builder: (context, c) {
            final span = TextPainter(
              text: TextSpan(text: text, style: style),
              maxLines: 4,
              textDirection: Directionality.of(context),
            )..layout(maxWidth: c.maxWidth);
            if (!span.didExceedMaxLines) return const SizedBox.shrink();
            return Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                style: TextButton.styleFrom(padding: EdgeInsets.zero),
                onPressed: () => setState(() => _expanded = !_expanded),
                child: Text(_expanded ? 'Thu gọn' : 'Xem thêm'),
              ),
            );
          },
        ),
      ],
    );
  }
}
