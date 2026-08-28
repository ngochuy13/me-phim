import 'package:flutter/material.dart';

import '../models/movie.dart';
import '../theme/tokens.dart';
import '../utils/responsive.dart';
import 'movie_poster_card.dart';

/// Bố cục lưới poster dùng chung — số cột theo bề rộng, tỉ lệ ô, cache poster
/// đúng cỡ hiển thị. [movieGridOf] dựng một [SliverGridDelegate] từ bề rộng;
/// [cellWidthFor] tính bề rộng thực mỗi ô để cache ảnh khỏi upscale nhoè.
abstract final class MovieGridLayout {
  static const double ratio = 0.58;

  static int columns(double width) => Breakpoints.movieColumns(width);

  static double cellWidth(double totalWidth, int columns) =>
      (totalWidth - 12 * 2 - (columns - 1) * 12) / columns;

  static SliverGridDelegate delegate(double totalWidth) {
    final columns = Breakpoints.movieColumns(totalWidth);
    return SliverGridDelegateWithFixedCrossAxisCount(
      crossAxisCount: columns,
      mainAxisSpacing: 16,
      crossAxisSpacing: 12,
      childAspectRatio: ratio,
    );
  }
}

/// Lưới poster phim dùng chung cho mọi màn danh sách (Home + Search + gợi ý).
///
/// Gom bố cục giống nhau — số cột theo bề rộng, tỉ lệ ô, cache poster đúng cỡ
/// hiển thị, footer spinner khi còn trang — từng chỗ lặp 5 lần. Nhận `movies`,
/// tự tính cột/ô, thêm một ô spinner cuối khi `hasMore`. Mọi màu từ token.
class MoviePosterGrid extends StatelessWidget {
  final List<Movie> movies;
  final ValueChanged<Movie> onTap;
  final ScrollController? controller;

  /// Còn trang nào để hiển thị spinner footer không.
  final bool hasMore;

  /// True khi lồng trong một [ListView] (phải tự đo chiều cao, không cuộn riêng).
  final bool shrinkWrap;

  /// True để lưới luôn cuộn được ngay cả khi nội dung ngắn (cho pull-to-refresh).
  final bool alwaysScrollable;

  /// Lề trên — Home cần đè xuống sau thanh filter chips.
  final double topPadding;

  const MoviePosterGrid({
    super.key,
    required this.movies,
    required this.onTap,
    this.controller,
    this.hasMore = false,
    this.shrinkWrap = false,
    this.alwaysScrollable = false,
    this.topPadding = 0,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final columns = MovieGridLayout.columns(width);
        final cellWidth = MovieGridLayout.cellWidth(width, columns);
        final physics = shrinkWrap
            ? const NeverScrollableScrollPhysics()
            : alwaysScrollable
            ? const AlwaysScrollableScrollPhysics()
            : null;
        return GridView.builder(
          controller: controller,
          shrinkWrap: shrinkWrap,
          physics: physics,
          padding: EdgeInsets.fromLTRB(12, topPadding, 12, 24),
          gridDelegate: MovieGridLayout.delegate(width),
          itemCount: movies.length + (hasMore ? 1 : 0),
          itemBuilder: (context, i) => _cell(i, cellWidth: cellWidth),
        );
      },
    );
  }

  Widget _cell(int i, {required double cellWidth}) {
    if (i >= movies.length) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(12),
          child: SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(strokeWidth: 2.5),
          ),
        ),
      );
    }
    final movie = movies[i];
    return MoviePosterCard(
      movie: movie,
      width: cellWidth,
      onTap: () => onTap(movie),
    );
  }
}

/// Placeholder shimmer cho lưới khi đang nạp bản đầu — giữ đúng số cột để khi
/// dữ liệu về không bị nhảy layout.
class MoviePosterGridPlaceholder extends StatelessWidget {
  final double topPadding;
  const MoviePosterGridPlaceholder({super.key, this.topPadding = 0});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = Breakpoints.movieColumns(constraints.maxWidth);
        return GridView.builder(
          padding: EdgeInsets.fromLTRB(12, topPadding, 12, 24),
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            mainAxisSpacing: 16,
            crossAxisSpacing: 12,
            childAspectRatio: 0.58,
          ),
          itemCount: columns * 3,
          itemBuilder: (_, _) => Container(
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(AppCard.radius),
            ),
          ),
        );
      },
    );
  }
}
