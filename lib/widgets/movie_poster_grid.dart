import 'package:flutter/material.dart';

import '../models/movie.dart';
import '../theme/tokens.dart';
import '../utils/responsive.dart';
import 'load_more_footer.dart';
import 'movie_poster_card.dart';
import 'skeleton.dart';

/// Bố cục lưới poster dùng chung — số cột theo bề rộng, tỉ lệ ô, cache poster
/// đúng cỡ hiển thị. [MovieGridLayout.delegate] dựng [SliverGridDelegate] từ bề
/// rộng; [MovieGridLayout.cellWidth] tính bề rộng thực mỗi ô để cache ảnh khỏi
/// upscale nhoè.
abstract final class MovieGridLayout {
  static const double mainSpacing = 16;
  static const double crossSpacing = 12;

  /// Lề ngang của lưới: desktop thoáng hơn, điện thoại sát mép để ô poster to
  /// nhất có thể trên màn hẹp.
  static double gutter(BuildContext context) =>
      Breakpoints.isWide(context) ? AppGridGutter.wide : AppGridGutter.narrow;

  static int columns(double width) => Breakpoints.movieColumns(width);

  static double cellWidth(double totalWidth, int columns, double gutter) =>
      (totalWidth - gutter * 2 - (columns - 1) * crossSpacing) / columns;

  /// Chiều cao một ô = poster 2:3 theo bề rộng ô + khoảng hở + **chiều cao
  /// thật** của hai dòng chữ dưới poster.
  ///
  /// Không dùng `childAspectRatio` cố định: poster co giãn theo bề rộng còn
  /// chữ thì không, nên một tỉ lệ đúng ở màn này lại thiếu vài pixel ở màn khác
  /// (iPhone 17 thiếu 4px -> sọc vàng "BOTTOM OVERFLOWED" dưới mọi thẻ), và
  /// càng thiếu khi người dùng phóng to cỡ chữ hệ thống.
  static SliverGridDelegate delegate(BuildContext context, double totalWidth) {
    final cols = columns(totalWidth);
    final cell = cellWidth(totalWidth, cols, gutter(context));
    return SliverGridDelegateWithFixedCrossAxisCount(
      crossAxisCount: cols,
      mainAxisSpacing: mainSpacing,
      crossAxisSpacing: crossSpacing,
      mainAxisExtent: cardHeight(context, cell),
    );
  }

  /// Chiều cao đủ cho một [MoviePosterCard] rộng [width] — dùng chung cho lưới
  /// và dải ngang "Phim liên quan".
  static double cardHeight(BuildContext context, double width) =>
      width * 3 / 2 + MoviePosterCard.captionGap + _captionHeight(context);

  /// Hai dòng chữ của [MoviePosterCard] (tên + năm/ngôn ngữ) đo bằng đúng kiểu
  /// chữ và hệ số phóng chữ đang dùng. Mẫu đo có cả dấu tiếng Việt lẫn chữ Hán
  /// vì font dự phòng của chữ Hán cao dòng hơn font Latin.
  static double _captionHeight(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scaler = MediaQuery.textScalerOf(context);
    double line(TextStyle? style) {
      final painter = TextPainter(
        text: TextSpan(text: 'Ấg漢', style: style),
        textDirection: TextDirection.ltr,
        textScaler: scaler,
        maxLines: 1,
      )..layout();
      final height = painter.height;
      painter.dispose();
      return height;
    }

    return (line(text.bodyMedium) + line(text.bodySmall)).ceilToDouble();
  }
}

/// Hai mức lề của lưới. Tách hằng số ra đây để skeleton và lưới thật không bao
/// giờ lệch nhau — lệch là dữ liệu về thì cả lưới trượt ngang một nhịp.
abstract final class AppGridGutter {
  static const double wide = 20;
  static const double narrow = 12;
}

/// Lưới poster dưới dạng **sliver** để màn hình còn ghép thêm hero/thanh lọc
/// vào cùng một mạch cuộn.
///
/// Trước đây footer "đang tải thêm" bị nhét vào một ô lưới cao 2:3 — spinner
/// lọt thỏm giữa một ô rỗng, còn khi tải lỗi thì chẳng có gì để bấm. Giờ footer
/// là một dải riêng chạy hết bề ngang: quay khi đang tải, "Tải thêm" khi lỗi,
/// "— Đã hết N phim —" khi xong.
List<Widget> movieGridSlivers({
  required BuildContext context,
  // Bề rộng THỰC của vùng lưới, không phải của màn hình: lưới nằm trong
  // ContentWidth nên trên desktop rộng hai số này lệch nhau, và lấy nhầm số
  // màn hình thì poster bị cache ở cỡ to hơn ô, tốn RAM vô ích.
  required double width,
  required List<Movie> movies,
  required ValueChanged<Movie> onTap,
  required bool hasMore,
  bool loadingMore = false,
  bool loadMoreFailed = false,
  VoidCallback? onRetryMore,
  double topPadding = 0,
  // Dải chân trang chỉ có nghĩa với lưới **phân trang**. Một strip gợi ý cố
  // định 12 phim mà đóng dấu "— Đã hết 12 phim —" thì đọc như thể nguồn chỉ có
  // ngần ấy phim.
  bool showFooter = true,
}) {
  final gutter = MovieGridLayout.gutter(context);
  final columns = MovieGridLayout.columns(width);
  final cellWidth = MovieGridLayout.cellWidth(width, columns, gutter);
  return [
    SliverPadding(
      padding: EdgeInsets.fromLTRB(gutter, topPadding, gutter, 0),
      sliver: SliverGrid.builder(
        gridDelegate: MovieGridLayout.delegate(context, width),
        itemCount: movies.length,
        itemBuilder: (context, i) => MoviePosterCard(
          movie: movies[i],
          width: cellWidth,
          onTap: () => onTap(movies[i]),
        ),
      ),
    ),
    if (showFooter)
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.only(bottom: 24),
          child: LoadMoreFooter(
            loading: loadingMore,
            // Tải lỗi -> vẫn "còn nữa", nhưng kèm nút để người dùng chủ động
            // thử lại; không có nút thì màn kẹt vĩnh viễn ở nửa danh sách.
            hasMore: hasMore || loadMoreFailed,
            onLoadMore: loadMoreFailed ? onRetryMore : null,
            total: hasMore || loadMoreFailed ? null : movies.length,
            unitLabel: 'phim',
          ),
        ),
      ),
  ];
}

/// Khung xương lưới dạng **sliver** — cho màn ghép nhiều mục trong một mạch
/// cuộn (mục gợi ý của màn tìm kiếm). Cùng số cột/lề với lưới thật nên dữ liệu
/// về không làm layout nhảy.
Widget movieGridSkeletonSliver({
  required BuildContext context,
  required double width,
  int rows = 2,
  double topPadding = 0,
}) {
  final gutter = MovieGridLayout.gutter(context);
  return SliverPadding(
    padding: EdgeInsets.fromLTRB(gutter, topPadding, gutter, AppSpace.section),
    sliver: SliverGrid.builder(
      gridDelegate: MovieGridLayout.delegate(context, width),
      itemCount: MovieGridLayout.columns(width) * rows,
      itemBuilder: (_, _) => const MoviePosterCardSkeleton(),
    ),
  );
}

/// Lưới poster tự cuộn — cho màn chỉ có mỗi lưới (kết quả tìm kiếm, gợi ý).
/// Màn nào cần ghép hero/thanh lọc thì dùng [movieGridSlivers] trực tiếp.
class MoviePosterGrid extends StatelessWidget {
  final List<Movie> movies;
  final ValueChanged<Movie> onTap;
  final ScrollController? controller;

  final bool hasMore;
  final bool loadingMore;
  final bool loadMoreFailed;
  final VoidCallback? onRetryMore;

  /// True để lưới luôn cuộn được ngay cả khi nội dung ngắn (cho pull-to-refresh).
  final bool alwaysScrollable;

  final double topPadding;

  const MoviePosterGrid({
    super.key,
    required this.movies,
    required this.onTap,
    this.controller,
    this.hasMore = false,
    this.loadingMore = false,
    this.loadMoreFailed = false,
    this.onRetryMore,
    this.alwaysScrollable = false,
    this.topPadding = 0,
  });

  @override
  Widget build(BuildContext context) {
    return ContentWidth(
      child: LayoutBuilder(
        builder: (context, constraints) => CustomScrollView(
          controller: controller,
          physics: alwaysScrollable
              ? const AlwaysScrollableScrollPhysics()
              : null,
          slivers: movieGridSlivers(
            context: context,
            width: constraints.maxWidth,
            movies: movies,
            onTap: onTap,
            hasMore: hasMore,
            loadingMore: loadingMore,
            loadMoreFailed: loadMoreFailed,
            onRetryMore: onRetryMore,
            topPadding: topPadding,
          ),
        ),
      ),
    );
  }
}

/// Khung lưới lúc nạp bản đầu — cùng số cột, cùng lề, cùng dáng ô với lưới
/// thật, nên khi dữ liệu về không có cú nhảy layout nào.
class MoviePosterGridPlaceholder extends StatelessWidget {
  final double topPadding;
  const MoviePosterGridPlaceholder({super.key, this.topPadding = 0});

  @override
  Widget build(BuildContext context) {
    final gutter = MovieGridLayout.gutter(context);
    return ContentWidth(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final columns = MovieGridLayout.columns(constraints.maxWidth);
          return GridView.builder(
            padding: EdgeInsets.fromLTRB(gutter, topPadding, gutter, 24),
            // Khung xương không được cuộn: nó chỉ giữ chỗ, cuộn được sẽ làm
            // người dùng tưởng phía dưới đã có phim.
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: MovieGridLayout.delegate(
              context,
              constraints.maxWidth,
            ),
            itemCount: columns * 3,
            itemBuilder: (_, _) => const MoviePosterCardSkeleton(),
          );
        },
      ),
    );
  }
}
