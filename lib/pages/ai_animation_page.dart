import 'package:flutter/material.dart';

import '../models/movie.dart';
import '../services/aggregate/aggregated_movies.dart';
import '../services/aggregate/multi_source_feed.dart';
import '../services/aggregate/source_api_pool.dart';
import '../services/movie_api.dart';
import '../services/prefs.dart';
import '../theme/tokens.dart';
import '../utils/responsive.dart';
import '../widgets/movie_poster_grid.dart';
import '../widgets/paginated_list_controller.dart';
import '../widgets/status_views.dart';
import 'detail_page.dart';

/// Tab **Hoạt hình AI** — phim hoạt hình làm bằng AI (AI漫剧) gom từ các nguồn
/// trong `SourceRegistry.aiAnimation`, mới cập nhật trước.
///
/// Tách khỏi trang chủ có chủ ý: hai kho Trung ra phim liên tục, trộn chung là
/// phim Vietsub bị đẩy hết xuống dưới.
class AiAnimationPage extends StatefulWidget {
  final SourceApiPool pool;
  final Prefs prefs;

  const AiAnimationPage({super.key, required this.pool, required this.prefs});

  @override
  State<AiAnimationPage> createState() => _AiAnimationPageState();
}

class _AiAnimationPageState extends State<AiAnimationPage> {
  late final PaginatedListController<Movie> _list;
  late MultiSourceFeed _feed = _buildFeed();

  bool _loading = true;
  Object? _error;

  MultiSourceFeed _buildFeed() => AggregatedMovies(
    pool: widget.pool,
    sources: widget.prefs.aiAnimationSources,
    preferred: null,
  ).listing(const MovieFilter());

  @override
  void initState() {
    super.initState();
    _list = PaginatedListController<Movie>(
      loadPage: (page) {
        if (page == 1) _feed.reset();
        return _feed.nextBatch();
      },
      // Hai nguồn có thể trùng id số — khoá phải kèm nguồn.
      idOf: (m) => '${m.sourceId}:${m.id}',
    )..start();
    _list.addListener(_onListChanged);
    // Tab sống trong `IndexedStack`: bật/tắt nguồn ở tab Nguồn không dựng lại
    // màn này, phải tự nghe.
    widget.prefs.activeSourcesRevision.addListener(_onSourcesChanged);
    _load();
  }

  @override
  void dispose() {
    widget.prefs.activeSourcesRevision.removeListener(_onSourcesChanged);
    _list.removeListener(_onListChanged);
    _list.dispose();
    super.dispose();
  }

  void _onListChanged() {
    if (mounted) setState(() {});
  }

  void _onSourcesChanged() {
    if (!mounted) return;
    setState(() => _feed = _buildFeed());
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    _list.reset();
    await _list.loadMore(force: true);
    if (!mounted) return;
    setState(() {
      _loading = false;
      _error = _list.error;
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Hoạt hình AI'),
      actions: [
        IconButton(
          tooltip: 'Làm mới',
          icon: const Icon(Icons.refresh_rounded),
          onPressed: _load,
        ),
      ],
    ),
    body: SafeArea(
      top: false,
      child: ContentWidth(
        child: LayoutBuilder(
          builder: (context, constraints) => _body(constraints.maxWidth),
        ),
      ),
    ),
  );

  Widget _body(double width) {
    if (widget.prefs.aiAnimationSources.isEmpty) {
      return const EmptyView(
        icon: Icons.auto_awesome_outlined,
        message: 'Các nguồn hoạt hình AI đang tắt',
        hint: 'Bật "Lượng Tử AI" hoặc "Bạo Phong AI" ở tab Nguồn.',
      );
    }
    if (_loading) {
      return const MoviePosterGridPlaceholder(topPadding: AppSpace.normal);
    }
    if (_error != null && _list.isEmpty) {
      return ErrorView(message: ErrorView.friendly(_error!), onRetry: _load);
    }
    if (_list.isEmpty) {
      return EmptyView(
        icon: Icons.auto_awesome_outlined,
        message: 'Chưa tải được phim hoạt hình AI nào',
        action: FilledButton.tonal(
          onPressed: _load,
          child: const Text('Thử lại'),
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: CustomScrollView(
        controller: _list.scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverToBoxAdapter(child: _languageNote()),
          ...movieGridSlivers(
            context: context,
            width: width,
            movies: _list.items,
            onTap: _openDetail,
            hasMore: _list.hasMore,
            loadingMore: _list.loading,
            loadMoreFailed: _list.error != null,
            onRetryMore: _list.retryMore,
            topPadding: AppSpace.tight,
          ),
        ],
      ),
    );
  }

  /// Nói trước nguồn nào có tiếng Việt — đỡ bấm vào phim Trung rồi mới thấy
  /// không có phụ đề.
  Widget _languageNote() => Padding(
    padding: const EdgeInsets.fromLTRB(
      AppSpace.loose,
      AppSpace.normal,
      AppSpace.loose,
      0,
    ),
    child: Text(
      'Phim hoạt hình làm bằng AI · bản YouTube có thuyết minh/Vietsub, '
      'bản Lượng Tử/Bạo Phong là tiếng Trung chưa có phụ đề',
      style: Theme.of(
        context,
      ).textTheme.bodySmall?.copyWith(color: context.palette.textFaint),
    ),
  );

  void _openDetail(Movie movie) => Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => DetailPage(
        api: widget.pool.of(movie.sourceId),
        pool: widget.pool,
        prefs: widget.prefs,
        movie: movie,
      ),
    ),
  );
}
