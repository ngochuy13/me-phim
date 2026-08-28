import 'dart:async';

import 'package:flutter/material.dart';

import '../models/movie.dart';
import '../theme/tokens.dart';
import 'movie_cover.dart';

/// Banner quay "Xem nhiều" — datadriven, tự chuyển trang, có dot indicator.
///
/// Lấy danh sách mới từ cha (không gọi API ở đây). [onTap] để mở chi tiết.
/// Tự chuyển mỗi 5s, tạm dừng khi người dùng bắt tay rê. Có trên 1 trang mới
/// bật auto; 1 trang thì đứng yên. Mọi màu từ token `context.palette`.
class MovieHeroCarousel extends StatefulWidget {
  final List<Movie> movies;
  final ValueChanged<Movie> onTap;
  const MovieHeroCarousel({
    super.key,
    required this.movies,
    required this.onTap,
  });

  @override
  State<MovieHeroCarousel> createState() => _MovieHeroCarouselState();
}

class _MovieHeroCarouselState extends State<MovieHeroCarousel> {
  final _controller = PageController(viewportFraction: 0.92);

  Timer? _autoTimer;
  bool _paused = false;
  int _index = 0;

  bool get _canAuto => widget.movies.length > 1;

  void _restartTimer() {
    _autoTimer?.cancel();
    if (!_canAuto) return;
    _autoTimer = Timer(const Duration(seconds: 5), _autoAdvance);
  }

  Future<void> _autoAdvance() async {
    if (!mounted || _paused || !_canAuto) return;
    final next = (_controller.page?.round() ?? 0) + 1;
    // Có thể bị huỷ giữa chừng (rời màn) — bọc try/catch để animateToPage thất bại
    // vì controller đã dispose không thành lỗi async unhandled.
    try {
      await _controller.animateToPage(
        next % widget.movies.length,
        duration: const Duration(milliseconds: 450),
        curve: Curves.easeOutCubic,
      );
    } catch (_) {
      // Rời màn giữa animation — bỏ qua, timer đã được dispose ở dưới.
    }
  }

  void _handleInteraction(ScrollStartNotification n) {
    // Chỉ pause khi ngón tay đè (drag) — animateToPage tự chuyển cũng phát
    // ScrollStartNotification nhưng không được pause, nếu không sẽ giết auto
    // ngay lượt đầu.
    if (n.dragDetails == null) return;
    _paused = true;
    _autoTimer?.cancel();
  }

  /// Kết thúc một cú rê — dù về cùng trang (không có onPageChanged) cũng nối lại
  /// chu kỳ, tránh để `_paused` kẹt `true` làm auto chết vĩnh viễn.
  void _handleEnd(ScrollEndNotification n) {
    if (_paused) {
      _paused = false;
      _restartTimer();
    }
  }

  @override
  void initState() {
    super.initState();
    _restartTimer();
  }

  @override
  void dispose() {
    _autoTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  /// Khi list phim đổi (đổi nguồn, tải lại): nếu trang hiện tại vượt quá list
  /// mới thì nhảy về trang cuối — tránh "trông chờ" framework auto-clamp PageView
  /// và sửa luôn dot cho đúng; âm lượng đổi nguồn hiếm nhưng phải chủ động.
  /// Vượt qua ngưỡng quay (0→≥2 phim) thì khởi động auto — trước đó list rỗng/1
  /// phim initState chưa khởi động được.
  @override
  void didUpdateWidget(MovieHeroCarousel old) {
    super.didUpdateWidget(old);
    final newLength = widget.movies.length;
    final crossedThreshold = old.movies.length <= 1 && newLength > 1;
    if (newLength == 0) {
      // Rỗng -> build trả SizedBox.shrink; chỉ reset index, không đụng controller.
      _index = 0;
      return;
    }
    if (_index >= newLength) {
      // Trang hiện vượt quá list mới -> nhảy về trang cuối, sửa dot cho khớp.
      final target = newLength - 1;
      _index = target;
      if (_controller.hasClients) _controller.jumpToPage(target);
      _restartTimer();
    } else if (crossedThreshold) {
      _restartTimer();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.movies.isEmpty) return const SizedBox.shrink();
    return Column(
      children: [
        const SizedBox(height: 8),
        SizedBox(
          height: 200,
          child: NotificationListener<ScrollNotification>(
            onNotification: (n) {
              if (n is ScrollStartNotification) {
                _handleInteraction(n);
              } else if (n is ScrollEndNotification) {
                _handleEnd(n);
              }
              return false;
            },
            child: PageView.builder(
              controller: _controller,
              itemCount: widget.movies.length,
              onPageChanged: (i) {
                _paused = false;
                setState(() => _index = i);
                _restartTimer();
              },
              itemBuilder: (context, i) {
                final m = widget.movies[i];
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: _HeroCard(movie: m, onTap: () => widget.onTap(m)),
                );
              },
            ),
          ),
        ),
        const SizedBox(height: 8),
        _HeroDots(index: _index, count: widget.movies.length),
      ],
    );
  }
}

/// Hàng chấm trạng thái — thuần (nhận [index] từ cha) nên không cần state riêng;
/// cha rebuild toàn giao diện khi chuyển trang là đủ nhẹ (6 phim).
class _HeroDots extends StatelessWidget {
  final int index;
  final int count;
  const _HeroDots({required this.index, required this.count});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ExcludeSemantics(
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (var i = 0; i < count; i++)
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              margin: const EdgeInsets.symmetric(horizontal: 3),
              width: i == index ? 18 : 6,
              height: 6,
              decoration: BoxDecoration(
                color: i == index ? scheme.primary : scheme.outlineVariant,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
        ],
      ),
    );
  }
}

/// Một thẻ hero: nền poster mờ + gradient, badge + tiêu đề + meta bên góc dưới.
class _HeroCard extends StatelessWidget {
  final Movie movie;
  final VoidCallback onTap;
  const _HeroCard({required this.movie, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final url = movie.backdrop.isNotEmpty ? movie.backdrop : movie.poster;
    return Semantics(
      button: true,
      label: 'Mở phim ${movie.title}',
      hint: 'Xem chi tiết và phát',
      excludeSemantics: true,
      child: Material(
        color: scheme.surfaceContainerHigh,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppCard.radius),
          side: BorderSide(color: scheme.outlineVariant),
        ),
        child: InkWell(
          onTap: onTap,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (url.isNotEmpty)
                MovieCover(
                  url: url,
                  fit: BoxFit.cover,
                  placeholderIconSize: 40,
                ),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                    colors: [Color(0xE6000000), Color(0x33000000)],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: scheme.primary,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        'Nổi bật',
                        style: TextStyle(
                          color: scheme.onPrimary,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      movie.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        height: 1.2,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _subtitle(movie),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _subtitle(Movie m) {
    final parts = <String>[
      if (m.yearLabel.isNotEmpty) m.yearLabel,
      if (m.quality.isNotEmpty) m.quality,
      if (m.genres.isNotEmpty) m.genres.take(3).join(' · '),
    ];
    if (parts.isNotEmpty) return parts.join(' · ');
    // Phim thiếu hết meta: fallback lần lượt lang -> tên gốc -> loại phim.
    if (m.lang.isNotEmpty) return m.lang;
    if (m.originTitle.isNotEmpty) return m.originTitle;
    return m.episodeLabel;
  }
}
