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

  /// Nạp danh sách thể loại cho filter chips (chips ẩn đi nếu tải lỗi).
  Future<void> _loadFacets() async {
    try {
      if (widget.api.can.categoryFilter) {
        final c = await widget.api.fetchCategories();
        if (mounted) setState(() => _categories = c);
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

  /// Nhóm thể loại nổi bật lướt nhanh — các loại phim người dùng hay theo dõi
  /// (viễn tưởng, hoạt hình…). Chỉ là *ưu tiên sắp xếp*, không thêm loại lạ:
  /// loại nào nguồn không có thì không hiện.
  static final List<String> _featuredGenres = <String>[
    'viễn tưởng',
    'hoạt hình',
    'hành động',
    'tình cảm',
    'kinh dị',
    'hài',
  ];

  Widget _filterBar() {
    final can = widget.api.can;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: Row(
        children: [
          if (can.sorts.length > 1) ..._sortChips(),
          if (can.typeFilter) ..._typeChips(),
          if (can.categoryFilter && _categories.isNotEmpty) ..._genreChips(),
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

  // ----- Loại phim: Tất cả / Phim lẻ / Phim bộ -----

  List<Widget> _typeChips() {
    const items = <(int, String)>[
      (0, 'Tất cả'),
      (1, 'Phim lẻ'),
      (2, 'Phim bộ'),
    ];
    return [
      for (final (value, label) in items)
        _chip(
          label: label,
          selected: _filter.type == value,
          onTap: () => _applyFilter(_filter.copyWith(type: value)),
        ),
    ];
  }

  // ----- Thể loại nổi bật (viễn tưởng, hoạt hình…) + danh sách đầy đủ -----

  List<Widget> _genreChips() {
    // Ưu tiên loại nổi bật lên trước (viễn tưởng, hoạt hình…), phần còn lại
    // giữ phía sau. Luôn dùng danh sách *thật* từ nguồn — loại không có thì bỏ.
    final order = <String>{for (final g in _featuredGenres) g.toLowerCase()};
    final items = List<Category>.of(_categories)
      ..sort((a, b) {
        final ai = order.contains(a.name.toLowerCase());
        final bi = order.contains(b.name.toLowerCase());
        return (bi ? 1 : 0) - (ai ? 1 : 0);
      });
    final all = _filter.category;

    return [
      for (final c in items.take(8))
        _chip(
          label: c.name,
          selected: c.id == all.id,
          onTap: () => _applyFilter(
            _filter.copyWith(
              category: c.id == all.id ? kAllCategories : c,
              sort: _filter.sort,
            ),
          ),
        ),
      if (items.length > 8)
        _chip(
          label: 'Tất cả thể loại',
          selected:
              all.id.isNotEmpty &&
              all.id != kAllCategories.id &&
              !items.take(8).any((c) => c.id == all.id),
          onTap: _pickGenre,
        ),
    ];
  }

  /// Chọn thể loại từ danh sách đầy đủ (bottom sheet) — thanh chỉ hiện nhóm
  /// nổi bật, đây là lối vào các loại ít gặp hơn.
  void _pickGenre() {
    showModalBottomSheet<Category>(
      context: context,
      showDragHandle: true,
      builder: (sheet) {
        return SafeArea(
          child: ListView(
            shrinkWrap: true,
            children: [
              ListTile(
                title: const Text('Tất cả thể loại'),
                selected: _filter.category.id.isEmpty,
                onTap: () => Navigator.of(sheet).pop(kAllCategories),
              ),
              for (final c in _categories)
                ListTile(
                  title: Text(c.name),
                  selected: c.id == _filter.category.id,
                  onTap: () => Navigator.of(sheet).pop(c),
                ),
            ],
          ),
        );
      },
    ).then((sel) {
      if (sel == null) return;
      _applyFilter(
        _filter.copyWith(
          category: sel.id == _filter.category.id ? kAllCategories : sel,
          sort: _filter.sort,
        ),
      );
    });
  }

  // Quốc gia / năm: bỏ khỏi thanh chính cho gọn — nguồn dùng `genres` + `type`
  // đã đủ. (Model/prefs/backend vẫn giữ để sau này bật lại được nếu cần.)

  Widget _chip({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: FilterChip(
        label: Text(label),
        selected: selected,
        onSelected: (_) => onTap(),
        visualDensity: VisualDensity.compact,
        // Tường minh để không lệ thuộc màu mặc định M3 (secondaryContainer ->
        // lavender). Không chọn: nền xám nhạt (cardBg), chữ mờ; chọn: accent
        // xanh + chữ trắng. Item không chọn phải THẤP hơn chọn — phân cấp rõ.
        backgroundColor: p.cardBg,
        selectedColor: p.accent,
        labelStyle: TextStyle(
          fontSize: AppControl.pillFontSize,
          fontWeight: AppControl.fontWeight,
          color: selected ? Colors.white : p.textSecondary,
        ),
        checkmarkColor: Colors.white,
        side: const BorderSide(color: Colors.transparent, width: 0),
      ),
    );
  }

  Widget _body() {
    if (_loading) return const _GridPlaceholder();
    if (_error != null) {
      return ErrorView(message: ErrorView.friendly(_error!), onRetry: _retry);
    }
    if (_movies.isEmpty) {
      return EmptyView(
        icon: Icons.movie_filter_outlined,
        message: 'Không có phim khớp bộ lọc',
        hint: 'Thử bỏ bộ lọc hoặc đổi nguồn phim.',
        action: FilledButton(
          onPressed: () => _applyFilter(MovieFilter()),
          child: const Text('Bỏ lọc'),
        ),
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
          // Bề rộng thực mỗi cell (trừ lề 12+12 + khoảng cách giữa cột) để
          // cache poster đúng kích thước hiển thị — tránh upscale nhoè.
          final cellWidth =
              (constraints.maxWidth - 12 * 2 - (columns - 1) * 12) / columns;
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
                width: cellWidth,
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
