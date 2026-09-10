import 'package:flutter/material.dart';

import '../models/category.dart';
import '../models/movie.dart';
import '../services/aggregate/source_api_pool.dart';
import '../services/movie_api.dart';
import '../services/prefs.dart';
import '../theme/tokens.dart';
import '../utils/responsive.dart';
import '../widgets/movie_poster_grid.dart';
import '../widgets/paginated_list_controller.dart';
import '../widgets/status_views.dart';
import 'detail_page.dart';

/// Danh sách phim của **một thể loại** — mở khi bấm chip thể loại ở trang chi
/// tiết.
///
/// Trang chi tiết chỉ có *tên* thể loại, còn API lọc bằng id/slug, nên màn này
/// tự hỏi nguồn danh mục rồi dò tên. Không dò ra thì nói thẳng là nguồn không
/// lọc được thể loại đó, kèm đường quay ra — chứ không để một lưới trắng.
class CategoryMoviesPage extends StatefulWidget {
  final MovieApi api;

  /// Kho facade theo nguồn — mở phim bằng đúng nguồn nó đến từ.
  final SourceApiPool pool;
  final Prefs prefs;

  /// Tên thể loại lấy từ `movie.genres` (đúng chữ nguồn trả về).
  final String genre;

  const CategoryMoviesPage({
    super.key,
    required this.api,
    required this.pool,
    required this.prefs,
    required this.genre,
  });

  @override
  State<CategoryMoviesPage> createState() => _CategoryMoviesPageState();
}

class _CategoryMoviesPageState extends State<CategoryMoviesPage> {
  late final PaginatedListController<Movie> _list;

  Category? _category;
  bool _loading = true;
  Object? _error;

  /// Nguồn có danh mục nhưng không có thể loại này — khác với lỗi mạng.
  bool _unsupported = false;

  @override
  void initState() {
    super.initState();
    _list = PaginatedListController<Movie>(
      loadPage: (page) => widget.api.fetchMovies(
        filter: MovieFilter(category: _category ?? kAllCategories),
        page: page,
      ),
      idOf: (m) => m.id,
    )..start();
    _list.addListener(_onChanged);
    _load();
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _list.removeListener(_onChanged);
    _list.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _unsupported = false;
    });
    try {
      final cats = await widget.api.fetchCategories();
      final want = widget.genre.trim().toLowerCase();
      Category? found;
      for (final c in cats) {
        if (c.name.trim().toLowerCase() == want ||
            c.slug.trim().toLowerCase() == want) {
          found = c;
          break;
        }
      }
      if (!mounted) return;
      if (found == null) {
        setState(() {
          _loading = false;
          _unsupported = true;
        });
        return;
      }
      _category = found;
      _list.reset();
      await _list.loadMore(force: true);
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = _list.error;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.genre, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
      body: ContentWidth(
        child: LayoutBuilder(
          builder: (context, constraints) => _body(constraints.maxWidth),
        ),
      ),
    );
  }

  Widget _body(double width) {
    if (_loading) {
      return const MoviePosterGridPlaceholder(topPadding: AppSpace.normal);
    }
    if (_unsupported) {
      return EmptyView(
        icon: Icons.filter_alt_off_outlined,
        message: 'Nguồn này không lọc được thể loại "${widget.genre}"',
        hint: 'Thử tìm theo tên phim xem sao.',
        action: FilledButton.tonal(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Quay lại'),
        ),
      );
    }
    if (_error != null) {
      return ErrorView(message: ErrorView.friendly(_error!), onRetry: _load);
    }
    if (_list.isEmpty) {
      return EmptyView(
        icon: Icons.movie_filter_outlined,
        message: 'Chưa có phim nào trong "${widget.genre}"',
        action: FilledButton.tonal(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Quay lại'),
        ),
      );
    }
    return CustomScrollView(
      controller: _list.scroll,
      slivers: movieGridSlivers(
        context: context,
        width: width,
        movies: _list.items,
        onTap: _openDetail,
        hasMore: _list.hasMore,
        loadingMore: _list.loading,
        loadMoreFailed: _list.error != null,
        onRetryMore: _list.retryMore,
        topPadding: AppSpace.normal,
      ),
    );
  }

  void _openDetail(Movie movie) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) =>
            DetailPage(
              api: widget.pool.of(movie.sourceId),
              pool: widget.pool,
              prefs: widget.prefs,
              movie: movie,
            ),
      ),
    );
  }
}
