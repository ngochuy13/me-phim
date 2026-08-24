import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../theme/tokens.dart';

/// Placeholder poster — tông "Grid" (nền gradient + icon phim). Dùng chung cho
/// mọi [MovieCover] để giữ đồng bộ thẩm mỹ khi ảnh chưa về hoặc tải lỗi.
class PosterPlaceholder extends StatelessWidget {
  final ColorScheme scheme;
  final double? width;
  final double? height;
  final double iconSize;

  const PosterPlaceholder({
    super.key,
    required this.scheme,
    this.width,
    this.height,
    this.iconSize = 28,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [scheme.surfaceContainerHighest, scheme.surfaceContainerHigh],
        ),
      ),
      child: Icon(Icons.movie_outlined, color: scheme.outline, size: iconSize),
    );
  }
}

/// Poster phim có **disk + memory cache** (qua `cached_network_image`) nên mở
/// lại app không phải tải lại ảnh. Thay cho `Image.network` rải rác.
///
/// Decode đúng cỡ hiển thị ([decodeWidth]) để không tốn RAM/thời gian decode
/// khi cuộn. Có [width]/[height] tường minh thì decode thẳng từ đó; không thì
/// bọc [LayoutBuilder] đo cỡ ô thật (hero dùng [AspectRatio] do cha quyết).
class MovieCover extends StatelessWidget {
  final String? url;
  final double? width;
  final double? height;
  final BoxFit fit;
  final double radius;
  final double placeholderIconSize;

  /// `null`/rỗng -> hiện placeholder luôn, không cố tải mạng.
  final bool enabled;

  const MovieCover({
    super.key,
    required this.url,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.radius = 0,
    this.placeholderIconSize = 28,
    this.enabled = true,
  });

  bool get _usable => enabled && url != null && url!.isNotEmpty;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final placeholder = PosterPlaceholder(
      scheme: scheme,
      width: width,
      height: height,
      iconSize: placeholderIconSize,
    );
    if (!_usable) return placeholder;

    final image = _image(placeholder, _decodeOf(context, width ?? 200));
    return RepaintBoundary(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: SizedBox(
          width: width,
          height: height,
          // Có width tường minh thì không cần LayoutBuilder (một layout pass
          // thừa cho TỪNG poster mỗi lần build); width null thì đo cỡ thật.
          child: width == null
              ? LayoutBuilder(
                  builder: (context, c) => _image(
                    placeholder,
                    _decodeOf(context, c.maxWidth.isFinite ? c.maxWidth : 200),
                  ),
                )
              : image,
        ),
      ),
    );
  }

  int _decodeOf(BuildContext context, double logical) =>
      (logical * MediaQuery.devicePixelRatioOf(context)).round();

  Widget _image(Widget placeholder, int decode) {
    return CachedNetworkImage(
      imageUrl: url!,
      width: width,
      height: height,
      fit: fit,
      memCacheWidth: decode,
      maxWidthDiskCache: decode,
      placeholder: (_, _) => placeholder,
      errorWidget: (_, _, _) => placeholder,
      fadeInDuration: AppMotion.hover,
      fadeInCurve: AppMotion.curve,
    );
  }
}
