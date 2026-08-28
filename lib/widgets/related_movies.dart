import 'package:flutter/material.dart';

import '../models/movie.dart';
import '../services/movie_api.dart';
import 'movie_poster_card.dart';

/// Dải phim liên quan ở trang chi tiết — "cùng thể loại với phim đang xem".
///
/// Tự nạp dữ liệu, tự loại phim đang xem, và **tự ẩn** khi rỗng / nguồn không
/// hỗ trợ / lỗi — dải phụ không được làm ồn trang chi tiết. Đổi phim thì cha
/// đổi `key` (id nằm trong key) để nạp lại, kèm guard thứ tự chống ghi đè ngược.
class RelatedMovies extends StatefulWidget {
  final MovieApi api;
  final Movie movie;
  final ValueChanged<Movie> onTap;

  const RelatedMovies({
    super.key,
    required this.api,
    required this.movie,
    required this.onTap,
  });

  @override
  State<RelatedMovies> createState() => _RelatedMoviesState();
}

class _RelatedMoviesState extends State<RelatedMovies> {
  static const double _cardWidth = 120;

  /// Khối chữ dưới bìa (tên 2 dòng + năm/ngôn ngữ). Là hằng để cộng vào chiều
  /// cao hàng; nhân với textScaler khi build để phóng chữ không tràn (D8).
  static const double _textBlock = 52;

  List<Movie> _movies = const [];
  int _gen = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(RelatedMovies old) {
    super.didUpdateWidget(old);
    // Cha đổi phim (mở phim liên quan khác) **hoặc** phim được bổ sung thể loại
    // (mở từ "Đang xem": movie lưu gọn không kèm genres, `_loadDetail` về sau
    // làm đầy) thì nạp lại dải mới.
    if (old.movie.id != widget.movie.id ||
        old.movie.genres != widget.movie.genres) {
      _load();
    }
  }

  Future<void> _load() async {
    // Không có thể loại mô tả -> chẳng biết tìm gì, giữ ẩn (didUpdateWidget sẽ
    // nạp lại khi phim được bổ sung thể loại).
    if (widget.movie.genres.isEmpty) return;
    final gen = ++_gen;
    try {
      final categories = await widget.api.fetchCategories();
      // Phim lưu thể loại dạng *tên*; map tên -> id để query đúng category.
      final byName = {for (final c in categories) c.name: c.id};
      final id = byName[widget.movie.genres.first];
      if (id == null || id.isEmpty) return; // Không thể loại khớp -> ẩn.
      final list = await widget.api.fetchMovies(
        filter: MovieFilter(
          category: categories.firstWhere((c) => c.id == id),
        ),
        page: 1,
      );
      // Bỏ lời gọi cũ (đổi phim giữa chừng nhờ didUpdateWidget tăng _gen) —
      // chỉ nhận kết quả mới nhất, không ghi đè dải bằng phim sai nguồn.
      if (!mounted || gen != _gen) return;
      setState(() {
        _movies = list.where((m) => m.id != widget.movie.id).toList();
      });
    } catch (_) {
      // Ẩn dải, giữ nguyên phần còn lại của trang.
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (_movies.isEmpty) return const SizedBox.shrink();
    // Chiều cao hàng = bìa 2:3 + khối chữ, khối chữ co giãn theo cỡ chữ hệ thống.
    final rowHeight =
        _cardWidth * 3 / 2 + _textBlock * MediaQuery.textScalerOf(context)
            .scale(1);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
          child: Text(
            'Phim liên quan',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        SizedBox(
          height: rowHeight,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            itemCount: _movies.length,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (context, i) {
              final m = _movies[i];
              return SizedBox(
                width: _cardWidth,
                child: MoviePosterCard(
                  movie: m,
                  onTap: () => widget.onTap(m),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
