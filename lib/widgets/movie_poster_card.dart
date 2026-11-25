import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../models/movie.dart';
import '../theme/tokens.dart';
import 'source_count_badge.dart';

/// Thẻ poster trong lưới "Phim mới".
///
/// Poster cố ý cache theo đúng kích thước hiển thị (`width` đã truyền) qua
/// `memCacheWidth` — **cấm** load ảnh full-size (vài trăm KB) vào ô ~120px của
/// lưới. Badge chất lượng + tiến độ tập đè lên ảnh để mắt lướt nhanh ra thông
/// tin, không cần bấm vào từng phim.
class MoviePosterCard extends StatelessWidget {
  final Movie movie;
  final VoidCallback? onTap;
  final double width;

  /// Khoảng hở giữa poster và tên phim — lưới cộng đúng số này khi tính chiều
  /// cao ô (`MovieGridLayout.delegate`).
  static const double captionGap = 6;

  const MoviePosterCard({
    super.key,
    required this.movie,
    this.onTap,
    this.width = 120,
  });

  /// Câu đọc lên cho trình đọc màn hình. Trước đây mỗi ô phát ra 3-4 node rời
  /// ("Tên phim", "2024 · Vietsub", "HD", "Tập 12/24") nên nghe xong không ghép
  /// lại được là của phim nào; gộp thành một câu.
  String _semanticLabel() {
    final parts = <String>[
      movie.title,
      if (movie.yearLabel.isNotEmpty) movie.yearLabel,
      if (movie.lang.isNotEmpty) movie.lang,
      if (movie.quality.isNotEmpty) movie.quality,
      if (movie.episodeLabel.isNotEmpty) movie.episodeLabel,
    ];
    return parts.join(', ');
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      label: _semanticLabel(),
      hint: 'Mở chi tiết phim',
      excludeSemantics: true,
      child: Tooltip(
        // Tên phim trong ô lưới cắt còn một dòng; trên desktop rê chuột là đọc
        // được đủ, khỏi phải bấm vào từng phim để biết tên.
        message: movie.title,
        waitDuration: const Duration(milliseconds: 600),
        child: _card(context, scheme),
      ),
    );
  }

  Widget _card(BuildContext context, ColorScheme scheme) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppCard.radius),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Poster giữ tỉ lệ 2:3 cố định — ảnh poster đều là 2:3 nên hiển thị
          // trọn, không bị cover-crop rồi kéo lên làm mất nét.
          AspectRatio(
            aspectRatio: 2 / 3,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(AppCard.radius),
              child: SizedBox.expand(
                child: _poster(
                  scheme,
                  (width * MediaQuery.devicePixelRatioOf(context)).round(),
                  (width * 3 / 2 * MediaQuery.devicePixelRatioOf(context))
                      .round(),
                ),
              ),
            ),
          ),
          const SizedBox(height: captionGap),
          _text(movie.title, style: Theme.of(context).textTheme.bodyMedium),
          if (movie.yearLabel.isNotEmpty)
            _text(
              '${movie.yearLabel} · ${movie.lang.isNotEmpty ? movie.lang : movie.quality}',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: scheme.outline),
            ),
        ],
      ),
    );
  }

  Widget _poster(ColorScheme scheme, int targetWidth, int targetHeight) {
    if (movie.poster.isEmpty) {
      return Container(
        color: scheme.surfaceContainerHighest,
        child: Icon(Icons.movie_outlined, size: 32, color: scheme.outline),
      );
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        CachedNetworkImage(
          imageUrl: movie.poster,
          fit: BoxFit.cover,
          // Cache theo bề rộng ô hiển thị tính bằng pixel vật lý — nếu chỉ dùng
          // logical px (~1x) thì trên màn retina (DPR 2.0) ảnh bị upscale nhoè.
          memCacheWidth: targetWidth,
          // ImageCache lọc ảnh quá nhỏ so với ô → phải cache đúng cỡ hiển thị.
          memCacheHeight: targetHeight,
          placeholder: (_, _) => Container(
            color: scheme.surfaceContainerHighest,
            child: Icon(Icons.movie_outlined, size: 32, color: scheme.outline),
          ),
          errorWidget: (_, _, _) => Container(
            color: scheme.surfaceContainerHighest,
            child: Icon(Icons.broken_image_outlined, color: scheme.outline),
          ),
        ),
        // Badge trên cùng — chất lượng (trái) + lang (phải).
        if (movie.quality.isNotEmpty || movie.lang.isNotEmpty)
          Positioned(
            top: 6,
            left: 6,
            child: _badge(
              text: movie.quality.isNotEmpty ? movie.quality : movie.lang,
            ),
          ),
        // Badge trên phải — số nguồn đang có phim này.
        if (movie.sourceCount > 1)
          Positioned(
            top: 6,
            right: 6,
            child: SourceCountBadge(count: movie.sourceCount, onCover: true),
          ),
        // Badge dưới — tiến độ tập.
        if (movie.episodeLabel.isNotEmpty)
          Positioned(
            left: 6,
            right: 6,
            bottom: 6,
            child: _badge(text: movie.episodeLabel, filled: true),
          ),
      ],
    );
  }

  Widget _badge({required String text, bool filled = false}) {
    final bg = filled
        ? Colors.black.withValues(alpha: 0.72)
        : Colors.black.withValues(alpha: 0.55);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        text,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }

  Widget _text(String text, {required TextStyle? style}) {
    return Text(
      text,
      style: style,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }
}
