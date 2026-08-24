import 'package:flutter/material.dart';

import '../models/category.dart';
import '../models/movie.dart';
import '../services/movie_api.dart';
import '../services/prefs.dart';
import '../theme/tokens.dart';
import '../utils/responsive.dart';
import '../widgets/movie_poster_card.dart';
import '../widgets/status_views.dart';
import 'detail_page.dart';

/// Tab "Phim mới": lưới poster, infinite scroll + pull-to-refresh, lọc theo
/// khả năng nguồn.
class HomePage extends StatefulWidget {
  final MovieApi api;
  final Prefs prefs;
  final Listenable? refreshTrigger;
  const HomePage({
    super.key,
    required this.api,
    required this.prefs,
    this.refreshTrigger,
  });

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final ScrollController _scroll = ScrollController();
  final List<Movie> _movies = [];
  MovieFilter _filter = MovieFilter();
  List<Category> _categories = const [];
  List<Category> _countries = const [];

  bool _loading = true; // bản nạp đầu
  bool _loadingMore = false; // bản nạp trang sau
  Object? _error;
  int _page = 1;
  bool _hasMore = true;

  @override
  void initState() {
    super.initState();
    _filter = widget.prefs.filter;
    _scroll.addListener(_onScroll);
    _load(initial: true);
    _loadFacets();
    // Đổi nguồn -> nạp lại cả bộ lọc thể loại/quốc gia lẫn danh sách theo nguồn mới.
    widget.refreshTrigger?.addListener(_onSourceChanged);
  }

  @override
  void dispose() {
    widget.refreshTrigger?.removeListener(_onSourceChanged);
    _scroll.removeListener(_onScroll);
    _scroll.dispose();
    super.dispose();
  }

  void _onSourceChanged() {
    _load(initial: true);
    _loadFacets();
  }

  void _onScroll() {
    if (_scroll.position.pixels >= _scroll.position.maxScrollExtent - 300) {
      _loadMore();
    }
  }

  /// Nạp thể loại/quốc gia cho filter chips — mỗi loại 1 lần gọi.
  Future<void> _loadFacets() async {
    try {
      if (widget.api.can.categoryFilter) {
        final c = await widget.api.fetchCategories();
        if (mounted) setState(() => _categories = c);
      }
      if (widget.api.can.countryFilter) {
        final c = await widget.api.fetchCountries();
        if (mounted) setState(() => _countries = c);
      }
    } catch (_) {
      // Chips ẩn đi khi không tải được là chấp nhận được; danh sách vẫn chạy.
    }
  }

  Future<void> _load({bool initial = false}) async {
    try {
      final list = await widget.api.fetchMovies(filter: _filter, page: 1);
      if (!mounted) return;
      setState(() {
        _movies
          ..clear()
          ..addAll(list);
        _page = 1;
        _hasMore = list.length >= 20;
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e;
      });
    }
  }

  Future<void> _loadMore() async {
    if (_loading || _loadingMore || !_hasMore) return;
    _loadingMore = true;
    try {
      final list = await widget.api.fetchMovies(
        filter: _filter,
        page: _page + 1,
      );
      if (!mounted) return;
      setState(() {
        _movies.addAll(list);
        _page++;
        _hasMore = list.length >= 20;
        _loadingMore = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingMore = false);
    }
  }

  /// Bấm "Thử lại" — nạp lại từ đầu cả lưới lẫn chips.
  Future<void> _retry() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    await _load(initial: true);
    _loadFacets();
  }

  Future<void> _onRefresh() => _load(initial: true);

  void _applyFilter(MovieFilter f) {
    setState(() {
      _filter = f;
      _loading = true;
    });
    widget.prefs.saveFilter(f);
    _load(initial: true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Phim mới')),
      body: Column(
        children: [
          if (widget.api.can.hasAnyFilter) _filterBar(),
          Expanded(child: _body()),
        ],
      ),
    );
  }

  Widget _filterBar() {
    final can = widget.api.can;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: Row(
        children: [
          if (can.sorts.length > 1) ..._sortChips(),
          if (can.categoryFilter && _categories.isNotEmpty)
            ..._facetChips(
              items: _categories,
              selected: _filter.category,
              onSelect: (c) => _applyFilter(
                _filter.copyWith(category: c, sort: _filter.sort),
              ),
            ),
          if (can.countryFilter && _countries.isNotEmpty)
            ..._facetChips(
              items: _countries,
              selected: _filter.country,
              onSelect: (c) => _applyFilter(
                _filter.copyWith(country: c, sort: _filter.sort),
              ),
            ),
          if (can.yearFilter) ..._yearChips(),
        ],
      ),
    );
  }

  List<Widget> _sortChips() {
    return [
      for (final s in widget.api.can.sorts)
        _chip(
          label: s.label,
          selected: _filter.sort == s,
          onTap: () => _applyFilter(_filter.copyWith(sort: s)),
        ),
    ];
  }

  List<Widget> _yearChips() {
    final current = DateTime.now().year;
    final years = <Category>[
      kAllYears,
      for (var y = current; y >= current - 6; y--)
        Category(id: y.toString(), name: y.toString(), slug: ''),
    ];
    return [
      for (final y in years)
        _chip(
          label: y.name,
          selected: _filter.year.toString() == y.id,
          onTap: () {
            final year = y == kAllYears ? 0 : int.tryParse(y.id) ?? 0;
            _applyFilter(_filter.copyWith(year: year));
          },
        ),
    ];
  }

  List<Widget> _facetChips({
    required List<Category> items,
    required Category selected,
    required ValueChanged<Category> onSelect,
  }) {
    return [
      for (final c in items)
        _chip(
          label: c.name,
          selected: c.id == selected.id,
          onTap: () => onSelect(c),
        ),
    ];
  }

  Widget _chip({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: FilterChip(
        label: Text(label),
        selected: selected,
        onSelected: (_) => onTap(),
        visualDensity: VisualDensity.compact,
      ),
    );
  }

  Widget _body() {
    if (_loading) return const _GridPlaceholder();
    if (_error != null) return ErrorView(error: _error!, onRetry: _retry);
    if (_movies.isEmpty) {
      return EmptyView(
        icon: Icons.movie_filter_outlined,
        title: 'Không có phim',
        hint: 'Thử bỏ bộ lọc hoặc đổi nguồn phim.',
        actionLabel: 'Bỏ lọc',
        onAction: () => _applyFilter(MovieFilter()),
      );
    }
    return RefreshIndicator(
      onRefresh: _onRefresh,
      child: LayoutBuilder(
        builder: (context, constraints) {
          // Cột theo bề rộng thực (cap 4) — không dùng MaxCrossAxisExtent nữa
          // vì trên màn rộng nó sinh quá nhiều cột, item nhỏ xíu xấu.
          final columns = Breakpoints.movieColumns(constraints.maxWidth);
          // Poster dọc (2:3) + 2 dòng text dưới — tỉ lệ cố định cho cell đủ cao.
          const ratio = 0.58;
          return GridView.builder(
            controller: _scroll,
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
            physics: const AlwaysScrollableScrollPhysics(),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: columns,
              mainAxisSpacing: 16,
              crossAxisSpacing: 12,
              childAspectRatio: ratio,
            ),
            itemCount: _movies.length + (_hasMore ? 1 : 0),
            itemBuilder: (context, i) {
              if (i >= _movies.length) {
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
              final movie = _movies[i];
              return MoviePosterCard(
                movie: movie,
                onTap: () => _openDetail(movie),
              );
            },
          );
        },
      ),
    );
  }

  void _openDetail(Movie movie) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) =>
            DetailPage(api: widget.api, prefs: widget.prefs, movie: movie),
      ),
    );
  }
}

/// Placeholder shimmer cho lưới khi đang nạp bản đầu — giữ đúng số cột với
/// lưới thật để khi dữ liệu về không bị nhảy layout.
class _GridPlaceholder extends StatelessWidget {
  const _GridPlaceholder();
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = Breakpoints.movieColumns(constraints.maxWidth);
        return GridView.builder(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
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
