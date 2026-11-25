import 'package:flutter/material.dart';

import '../models/category.dart';
import '../models/movie.dart';
import '../services/aggregate/aggregated_movies.dart';
import '../services/aggregate/home_scope.dart';
import '../services/aggregate/multi_source_feed.dart';
import '../services/aggregate/source_api_pool.dart';
import '../services/feed_cache.dart';
import '../services/movie_api.dart';
import '../services/prefs.dart';
import '../theme/tokens.dart';
import '../utils/responsive.dart';
import '../widgets/collapsing_hero.dart';
import '../widgets/movie_hero_carousel.dart';
import '../widgets/movie_poster_grid.dart';
import '../widgets/paginated_list_controller.dart';
import '../widgets/pill_choice.dart';
import '../widgets/source_menu_pill.dart';
import '../widgets/status_views.dart';
import 'detail_page.dart';
import 'search_page.dart';

/// Tab "Phim mới": lưới poster, cuộn-tải-tiếp + kéo-để-làm-mới, lọc theo khả
/// năng nguồn.
///
/// Cả trang là **một mạch cuộn** (`CustomScrollView`): banner nổi bật là hero
/// thu gọn dần theo cuộn thay vì một khối chết ghim trên đầu — trên điện thoại
/// nó từng ăn hơn 230px vĩnh viễn, cuộn qua rồi vẫn phải nhìn.
/// Trang chủ: banner + lưới phim gom từ **mọi nguồn đang bật**.
///
/// Nguồn đang chọn ở tab Nguồn không còn quyết định nội dung; nó chỉ là **nguồn
/// ưu tiên** khi một phim có mặt ở nhiều nguồn.
class HomePage extends StatefulWidget {
  final MovieApi api;
  final SourceApiPool pool;
  final Prefs prefs;
  final Listenable? refreshTrigger;
  const HomePage({
    super.key,
    required this.api,
    required this.pool,
    required this.prefs,
    this.refreshTrigger,
  });

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  late final PaginatedListController<Movie> _list;

  /// Các nguồn tham gia lượt gom. Không phải `final`: khung app giữ trang chủ
  /// sống trong `IndexedStack`, nên bật/tắt nguồn ở tab Nguồn **không** dựng
  /// lại màn này — phải tự nghe [Prefs.activeSourcesRevision].
  late HomeScope _homeScope = _scopeFor(widget.prefs.homeSourceId);
  late AggregatedMovies _aggregated = _buildAggregated();
  late MultiSourceFeed _feed = _aggregated.listing(_filter);

  HomeScope _scopeFor(String onlyId) => HomeScope(
    active: widget.prefs.activeSources,
    mixed: widget.prefs.feedSources,
    onlyId: onlyId,
  );

  /// Khả năng của **nhóm nguồn đang gom**, không phải của mỗi nguồn chính —
  /// điều khiển lọc hiện khi có nguồn nào đó làm được.
  SourceCapabilities get _can => _homeScope.can;

  AggregatedMovies _buildAggregated() => AggregatedMovies(
    pool: widget.pool,
    sources: _homeScope.feed,
    preferred: widget.api.source,
  );

  /// Dựng lại lượt gom sau khi phạm vi nguồn hoặc bộ lọc đổi. Gọi trong
  /// `setState`. Feed chụp bộ lọc lúc dựng, nên đổi lọc mà không dựng lại là
  /// lưới vẫn chạy theo lọc cũ.
  void _rescope(HomeScope scope, MovieFilter filter) {
    if (scope.only != _homeScope.only) {
      // Danh mục của nguồn cũ -> chọn vào là ra lưới rỗng; chờ bộ mới.
      _categories = const [];
      _countries = const [];
    }
    _homeScope = scope;
    _filter = filter.supportedBy(scope.can);
    _aggregated = _buildAggregated();
    _feed = _aggregated.listing(_filter);
  }

  /// Khoá cache phụ thuộc tập nguồn đang bật — tắt một nguồn là trang chủ khác
  /// hẳn, không được lấy lại bản chụp của tập nguồn cũ.
  String get _cacheKey =>
      FeedCache.scopeKey([for (final s in _homeScope.feed) s.id]);

  MovieFilter _filter = MovieFilter();
  List<Category> _categories = const [];
  List<Category> _countries = const [];

  bool _loading = true; // bản nạp đầu
  Object? _error; // lỗi của bản nạp đầu (lỗi tải thêm nằm trong `_list`)

  /// Lần cuối lưới nhận dữ liệu tươi từ nguồn — hiện dưới tiêu đề để người dùng
  /// biết mình đang nhìn phim mới hay bản cache từ lúc mở app.
  DateTime? _refreshedAt;

  /// Phim cho banner "Xem nhiều" — tải một lần khi mở Home, không chặn lưới
  /// (thiếu thì ẩn banner, lỗi thì nuốt im — banner là phụ).
  List<Movie> _hero = const [];
  bool _heroReady = false;

  /// Tăng mỗi lần bắt đầu nạp hero — lời gọi cũ trả về sau thì bị bỏ (banner
  /// không ghi đè bằng phim của nguồn trước đó khi đổi nguồn nhanh).
  int _heroLoadGen = 0;

  static const double _heroHeight = 232;

  @override
  void initState() {
    super.initState();
    _filter = widget.prefs.filter.supportedBy(_can);
    _list = PaginatedListController<Movie>(
      loadPage: _loadBatch,
      // Cùng một id ở hai nguồn là hai phim khác nhau -> khoá dedup phải kèm
      // nguồn, không thì nguồn thứ hai bị nuốt sạch.
      idOf: (m) => '${m.sourceId}:${m.id}',
    )..start();
    _list.addListener(_onListChanged);
    _load(initial: true);
    _loadFacets();
    _loadHero();
    // Đổi nguồn ưu tiên -> nạp lại cả bộ lọc thể loại lẫn danh sách.
    widget.refreshTrigger?.addListener(_onSourceChanged);
    // Bật/tắt nguồn -> đổi hẳn phạm vi gom.
    widget.prefs.activeSourcesRevision.addListener(_onActiveSourcesChanged);
  }

  @override
  void dispose() {
    widget.refreshTrigger?.removeListener(_onSourceChanged);
    _list.removeListener(_onListChanged);
    _list.dispose();
    super.dispose();
  }

  void _onListChanged() {
    if (mounted) setState(() {});
  }

  void _onSourceChanged() {
    setState(() {
      // Nguồn chính luôn nằm trong nhóm gom + là nguồn ưu tiên khi gộp trùng.
      _rescope(_scopeFor(_homeScope.only?.id ?? ''), _filter);
      _loading = true;
      _error = null;
      _heroReady = false;
      _hero = const [];
    });
    _load(initial: true);
    _loadFacets();
    _loadHero();
  }

  /// Một lượt phim kế tiếp. `page == 1` là tín hiệu "bắt đầu lại" của
  /// [PaginatedListController]; bộ gom giữ con trỏ trang riêng cho từng nguồn.
  Future<List<Movie>> _loadBatch(int page) {
    if (page == 1) _feed.reset();
    return _feed.nextBatch();
  }

  /// Tập nguồn đang bật vừa đổi: dựng lại lượt gom rồi tải từ đầu.
  void _onActiveSourcesChanged() {
    if (!mounted) return;
    setState(() {
      // Tắt đúng nguồn đang lọc -> HomeScope tự về "Tất cả".
      _rescope(_scopeFor(_homeScope.only?.id ?? ''), _filter);
    });
    _load(initial: true);
    _loadFacets();
    _loadHero();
  }

  /// Nạp phim "xem nhiều" cho banner, gom mọi nguồn đang bật. Không nguồn nào
  /// sắp xếp được kiểu này thì bỏ qua; lỗi mạng nuốt im — banner là phụ.
  Future<void> _loadHero() async {
    const heroFilter = MovieFilter(sort: SortOption.mostViewed);
    final canSort = _homeScope.feed.any(
      (s) => s.capabilities.sorts.contains(SortOption.mostViewed),
    );
    if (!canSort) return;
    final gen = ++_heroLoadGen;
    try {
      final list = await _aggregated.listing(heroFilter).nextBatch();
      if (!mounted || gen != _heroLoadGen) return;
      setState(() {
        _hero = list.take(6).toList();
        _heroReady = true;
      });
    } catch (_) {
      // Ẩn banner khi không tải được là chấp nhận được.
    }
  }

  /// Nạp danh sách thể loại + quốc gia cho thanh lọc (thanh ẩn nếu tải lỗi).
  /// Quốc gia tách riêng vì nó chạy chậm hơn và lỗi của nó không được làm hỏng
  /// lưới; lỗi mạng thì ẩn — lưới vẫn chạy.
  ///
  /// Đang lọc riêng một nguồn thì lấy đúng danh mục của nguồn đó — menu liệt kê
  /// thể loại nguồn ấy không có thì chọn vào là ra lưới rỗng.
  Future<void> _loadFacets() async {
    final only = _homeScope.only;
    final api = only == null ? widget.api : widget.pool.forSource(only);
    // Người dùng đổi nguồn trong lúc chờ -> danh mục này hết đúng.
    bool stale() => !mounted || only != _homeScope.only;
    try {
      if (api.can.categoryFilter) {
        final c = await api.fetchCategories();
        if (!stale()) setState(() => _categories = c);
      }
    } catch (_) {
      // Thanh lọc ẩn đi khi không tải được là chấp nhận được; lưới vẫn chạy.
    }
    try {
      if (api.can.countryFilter) {
        final c = await api.fetchCountries();
        if (!stale()) setState(() => _countries = c);
      }
    } catch (_) {
      // Ẩn control quốc gia khi không tải được là chấp nhận được.
    }
  }

  Future<void> _load({bool initial = false}) async {
    // Khởi động nhanh: có cache trang-1 của (nguồn, lọc) này thì render ngay,
    // rồi vẫn tải nền bản mới. Chỉ dùng khi lưới đang trống — tránh chớp trắng
    // ảnh khi chỉ đổi lọc trong phiên.
    if (initial && _list.isEmpty) {
      final cached = widget.prefs.feedCache.read(
        sourceId: _cacheKey,
        filter: _filter,
      );
      if (cached != null && cached.isNotEmpty) {
        _list.primeFromCache(cached, hasMore: true);
        // Bộ gom chưa hề phát những phim này (chúng đến từ cache) — báo cho nó
        // biết, không thì cuộn xuống là gặp lại đúng danh sách đang hiện.
        _feed.skip(cached);
        setState(() => _loading = false);
      }
    }

    _list.reset();
    try {
      await _list.loadMore();
      if (!mounted) return;
      widget.prefs.feedCache.save(
        sourceId: _cacheKey,
        filter: _filter,
        movies: _list.items,
      );
      setState(() {
        _loading = false;
        _error = null;
        _refreshedAt = DateTime.now();
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e;
      });
    }
  }

  /// Bấm "Thử lại" — nạp lại từ đầu cả lưới lẫn thanh lọc.
  Future<void> _retry() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    await _load(initial: true);
    _loadFacets();
  }

  /// Kéo-để-làm-mới: **không** clear lưới trước, nên không nháy về khung xương
  /// và giữ nguyên vị trí cuộn.
  Future<void> _onRefresh() async {
    try {
      await _list.replaceFirstPage();
      if (!mounted) return;
      widget.prefs.feedCache.save(
        sourceId: _cacheKey,
        filter: _filter,
        movies: _list.items,
      );
      setState(() {
        _error = null;
        _refreshedAt = DateTime.now();
      });
      _loadHero();
    } catch (e) {
      if (!mounted) return;
      // Danh sách cũ vẫn còn trên màn — báo bằng SnackBar chứ đừng thay nó
      // bằng màn lỗi trắng trơn.
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Chưa làm mới được: ${ErrorView.friendly(e)}'),
          action: SnackBarAction(label: 'Thử lại', onPressed: _onRefresh),
        ),
      );
    }
  }

  /// Lối vào chung của mọi thao tác lọc: đổi nguồn và/hoặc bộ lọc trong **một**
  /// lượt tải — "Bỏ lọc" đổi cả hai mà tải hai lần là nháy lưới.
  void _applyScope(MovieSource? source, MovieFilter f) {
    final sourceChanged = source != _homeScope.only;
    setState(() {
      _rescope(_homeScope.select(source), f);
      _loading = true;
      _error = null;
      if (sourceChanged) {
        _heroReady = false;
        _hero = const [];
      }
    });
    widget.prefs.saveFilter(_filter);
    if (sourceChanged) {
      widget.prefs.saveHomeSourceId(source?.id ?? '');
      _loadFacets();
      _loadHero();
    }
    _load(initial: true);
  }

  void _applyFilter(MovieFilter f) => _applyScope(_homeScope.only, f);

  // ----- Bộ lọc đang áp -----

  MovieFilter get _defaults => MovieFilter();

  /// Từng chiều lọc đang khác mặc định: nhãn + cách gỡ **đúng chiều đó**.
  ///
  /// Trước đây dải này là nhãn chết kèm mỗi nút "Xoá tất cả": muốn bỏ mỗi năm
  /// thì phải xoá sạch rồi chọn lại thể loại + loại phim từ đầu.
  List<({String label, VoidCallback clear})> _activeFilters() {
    final f = _filter;
    final only = _homeScope.only;
    return [
      // Nguồn đứng đầu vì nó giới hạn mạnh nhất.
      if (only != null) (label: only.label, clear: () => _applyScope(null, f)),
      if (f.sort != _defaults.sort)
        (
          label: f.sort.label,
          clear: () => _applyFilter(f.copyWith(sort: _defaults.sort)),
        ),
      if (f.type != 0)
        (
          label: switch (f.type) {
            1 => 'Phim lẻ',
            _ => 'Phim bộ',
          },
          clear: () => _applyFilter(f.copyWith(type: 0)),
        ),
      if (f.category.id.isNotEmpty)
        (
          label: f.category.name,
          clear: () => _applyFilter(f.copyWith(category: kAllCategories)),
        ),
      if (f.country.id.isNotEmpty)
        (
          label: f.country.name,
          clear: () => _applyFilter(f.copyWith(country: kAllCountries)),
        ),
      if (f.year != 0)
        (
          label: 'Năm ${f.year}',
          clear: () => _applyFilter(f.copyWith(year: 0)),
        ),
    ];
  }

  void _clearAllFilters() => _applyScope(null, MovieFilter());

  // ----- Thanh lọc -----

  /// Nhóm thể loại nổi bật lướt nhanh — các loại phim người dùng hay theo dõi.
  /// Chỉ là *ưu tiên sắp xếp*, không thêm loại lạ: loại nào nguồn không có thì
  /// không hiện.
  static const List<String> _featuredGenres = <String>[
    'viễn tưởng',
    'hoạt hình',
    'hành động',
    'tình cảm',
    'kinh dị',
    'hài',
  ];

  List<Widget> _sortPills() => [
    for (final s in _can.sorts)
      PillChoice(
        label: s.label,
        selected: _filter.sort == s,
        onTap: () => _applyFilter(_filter.copyWith(sort: s)),
      ),
  ];

  List<Widget> _typePills() {
    const items = <(int, String)>[
      (0, 'Tất cả'),
      (1, 'Phim lẻ'),
      (2, 'Phim bộ'),
    ];
    return [
      for (final (value, label) in items)
        PillChoice(
          label: label,
          selected: _filter.type == value,
          onTap: () => _applyFilter(_filter.copyWith(type: value)),
        ),
    ];
  }

  List<Widget> _genrePills() {
    // Ưu tiên loại nổi bật lên trước, phần còn lại giữ phía sau. Luôn dùng danh
    // sách *thật* từ nguồn — loại không có thì bỏ.
    final order = <String>{for (final g in _featuredGenres) g.toLowerCase()};
    final items = List<Category>.of(_categories)
      ..sort((a, b) {
        final ai = order.contains(a.name.toLowerCase());
        final bi = order.contains(b.name.toLowerCase());
        return (bi ? 1 : 0) - (ai ? 1 : 0);
      });
    final current = _filter.category;
    final head = items.take(8).toList();

    return [
      for (final c in head)
        PillChoice(
          label: c.name,
          selected: c.id == current.id,
          onTap: () => _applyFilter(
            _filter.copyWith(category: c.id == current.id ? kAllCategories : c),
          ),
        ),
      if (items.length > 8)
        PillChoice(
          label: _moreGenreLabel(head),
          selected: _pickedOutsideHead(head),
          showChevron: true,
          onTap: _pickGenre,
        ),
    ];
  }

  bool _pickedOutsideHead(List<Category> head) {
    final id = _filter.category.id;
    return id.isNotEmpty && !head.any((c) => c.id == id);
  }

  /// Pill mở danh sách đầy đủ hiện *tên loại đang chọn* khi loại đó không nằm
  /// trong nhóm nổi bật — nếu không thì người dùng thấy lưới đã lọc mà cả thanh
  /// chẳng pill nào sáng.
  String _moreGenreLabel(List<Category> head) =>
      _pickedOutsideHead(head) ? _filter.category.name : 'Thể loại khác';

  /// Chọn thể loại từ danh sách đầy đủ (bottom sheet) — thanh chỉ hiện nhóm nổi
  /// bật, đây là lối vào các loại ít gặp hơn.
  void _pickGenre() {
    showModalBottomSheet<Category>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheet) {
        return SafeArea(
          child: ConstrainedBox(
            // Sheet cao hết màn trên điện thoại thì danh sách 40 thể loại cuộn
            // được; để `shrinkWrap` như cũ là nó chỉ cao bằng nửa màn rồi kẹt.
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * 0.75,
            ),
            child: ListView(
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
          ),
        );
      },
    ).then((sel) {
      if (sel == null) return;
      _applyFilter(
        _filter.copyWith(
          category: sel.id == _filter.category.id ? kAllCategories : sel,
        ),
      );
    });
  }

  /// Pill mở chọn quốc gia — hiện tên nước đang lọc (mặc định "Quốc gia").
  Widget _countryPill() => PillChoice(
    label: _filter.country.id.isEmpty ? 'Quốc gia' : _filter.country.name,
    selected: _filter.country.id.isNotEmpty,
    icon: Icons.public_rounded,
    showChevron: true,
    onTap: _pickCountry,
  );

  /// Chọn quốc gia từ danh sách động của nguồn (bottom sheet), tương tự thể loại.
  void _pickCountry() {
    showModalBottomSheet<Category>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheet) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.75,
          ),
          child: ListView(
            children: [
              ListTile(
                title: const Text('Tất cả quốc gia'),
                selected: _filter.country.id.isEmpty,
                onTap: () => Navigator.of(sheet).pop(kAllCountries),
              ),
              for (final c in _countries)
                ListTile(
                  title: Text(c.name),
                  selected: c.id == _filter.country.id,
                  onTap: () => Navigator.of(sheet).pop(c),
                ),
            ],
          ),
        ),
      ),
    ).then((sel) {
      if (sel == null) return;
      _applyFilter(
        _filter.copyWith(
          country: sel.id == _filter.country.id ? kAllCountries : sel,
        ),
      );
    });
  }

  /// Pill mở chọn năm sản xuất — hiện năm đang lọc (mặc định "Năm").
  Widget _yearPill() => PillChoice(
    label: _filter.year == 0 ? 'Năm' : 'Năm ${_filter.year}',
    selected: _filter.year != 0,
    icon: Icons.calendar_month_rounded,
    showChevron: true,
    onTap: _pickYear,
  );

  /// Chọn năm sản xuất từ dải năm (hiện tại..vài thập kỷ trước) — bottom sheet,
  /// không phải dropdown để nhất quán với thể loại/quốc gia.
  void _pickYear() {
    final currentYear = DateTime.now().year;
    showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheet) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.6,
          ),
          child: ListView(
            children: [
              ListTile(
                title: const Text('Tất cả năm'),
                selected: _filter.year == 0,
                onTap: () => Navigator.of(sheet).pop(0),
              ),
              for (var y = currentYear; y >= currentYear - 30; y--)
                ListTile(
                  title: Text('Năm $y'),
                  selected: _filter.year == y,
                  onTap: () => Navigator.of(sheet).pop(y),
                ),
            ],
          ),
        ),
      ),
    ).then((y) {
      if (y == null) return;
      _applyFilter(_filter.copyWith(year: _filter.year == y ? 0 : y));
    });
  }

  // ----- Dựng màn -----

  double _gutter(BuildContext context) =>
      Breakpoints.isWide(context) ? AppGridGutter.wide : AppGridGutter.narrow;

  /// "vừa xong" / "5 phút trước" — đủ để biết dữ liệu còn tươi không, không cần
  /// đồng hồ chính xác.
  String? _freshnessLabel() {
    final at = _refreshedAt;
    if (at == null) return null;
    final mins = DateTime.now().difference(at).inMinutes;
    if (mins < 1) return 'Vừa cập nhật';
    if (mins < 60) return 'Cập nhật $mins phút trước';
    return 'Cập nhật ${mins ~/ 60} giờ trước';
  }

  /// Dòng phụ dưới tiêu đề: đang gom phim từ mấy nguồn, mấy nguồn đang lỗi.
  ///
  /// Trang chủ trộn phim của cả chục nguồn; không nói ra thì người dùng tưởng
  /// app chỉ đọc mỗi nguồn đang chọn, và mỗi lần vài nguồn chết lại tưởng app
  /// hỏng. Đây cũng là chỗ giải thích khi bộ lọc làm rụng bớt nguồn.
  String _scopeLabel() {
    final only = _homeScope.only;
    if (only != null) return 'Chỉ nguồn ${only.label}';
    final scope = _feed.scope;
    if (scope.degraded) {
      return 'Gom từ ${scope.live}/${scope.total} nguồn · '
          '${scope.failed} nguồn đang lỗi';
    }
    return 'Gom từ ${scope.total} nguồn';
  }

  @override
  Widget build(BuildContext context) {
    final fresh = _freshnessLabel();
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Phim mới'),
            Text(
              fresh == null ? _scopeLabel() : '${_scopeLabel()} · $fresh',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: context.palette.textFaint,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Làm mới',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _onRefresh,
          ),
          if (widget.api.can.search)
            IconButton(
              tooltip: 'Tìm phim',
              icon: const Icon(Icons.search),
              onPressed: _openSearch,
            ),
        ],
      ),
      body: SafeArea(
        top: false,
        // Nguồn đang lỗi thì đặt một banner trên mọi trạng thái (lưới / rỗng /
        // lỗi) để người dùng biết tại sao không thấy phim mới — không phải chỉ
        // hiện trong tab Nguồn.
        // Cảnh báo theo **lượt gom**, không theo một nguồn: trang chủ lấy phim
        // từ cả chục nguồn nên "nguồn đang lỗi" phải là con số, không phải một
        // cờ bật/tắt.
        child: Column(
          children: [
            if (_feed.scope.degraded) _sourceDownBanner(),
            Expanded(child: _body()),
          ],
        ),
      ),
    );
  }

  /// Cảnh báo có nguồn đang lỗi — ảnh hưởng thẳng tới lưới chính nên phải nhìn
  /// ra ngay trên Home, chứ không phải chôn trong tab Nguồn.
  Widget _sourceDownBanner() {
    final p = context.palette;
    return Material(
      // Fill trong suốt pha từ token `warn` — không gõ hex mới.
      color: p.warn.withValues(alpha: 0.14),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpace.loose,
          vertical: 10,
        ),
        child: Row(
          children: [
            Icon(Icons.cloud_off_outlined, size: 18, color: p.warn),
            const SizedBox(width: AppSpace.tight),
            Expanded(
              child: Text(
                '${_feed.scope.failed}/${_feed.scope.total} nguồn đang lỗi — '
                'phim từ những nguồn đó chưa tải được.',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: p.warn,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _body() {
    if (_loading) {
      return Column(
        children: [
          if (_showFilterBar) _filterBar(),
          const Expanded(child: MoviePosterGridPlaceholder(topPadding: 8)),
        ],
      );
    }
    if (_error != null) {
      return ErrorView(message: ErrorView.friendly(_error!), onRetry: _retry);
    }
    if (_list.isEmpty) {
      return Column(
        children: [
          if (_showFilterBar) _filterBar(),
          Expanded(
            child: EmptyView(
              icon: Icons.movie_filter_outlined,
              message: 'Không có phim khớp bộ lọc',
              hint: 'Thử bỏ bộ lọc hoặc đổi nguồn phim.',
              action: FilledButton.icon(
                onPressed: _clearAllFilters,
                icon: const Icon(Icons.filter_alt_off_outlined, size: 18),
                label: const Text('Bỏ lọc'),
              ),
            ),
          ),
        ],
      );
    }

    final active = _activeFilters();
    final showHero = _heroReady && _hero.isNotEmpty;
    return RefreshIndicator(
      onRefresh: _onRefresh,
      child: ContentWidth(
        child: LayoutBuilder(
          builder: (context, constraints) => CustomScrollView(
            controller: _list.scroll,
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              // Thanh lọc ghim lại: cuộn tới phim thứ 60 mà muốn đổi thể loại
              // thì không phải cuộn ngược lên đầu.
              if (_showFilterBar)
                SliverPersistentHeader(
                  pinned: true,
                  delegate: _FilterBarDelegate(
                    height: AppControl.pillHeight + AppSpace.normal * 2,
                    background: context.palette.windowBg,
                    child: _filterBar(),
                  ),
                ),
              if (active.isNotEmpty)
                SliverToBoxAdapter(child: _activeFilterStrip(active)),
              if (showHero)
                SliverPersistentHeader(
                  delegate: CollapsingHeroDelegate(
                    height: _heroHeight,
                    child: MovieHeroCarousel(movies: _hero, onTap: _openDetail),
                  ),
                ),
              ...movieGridSlivers(
                context: context,
                width: constraints.maxWidth,
                movies: _list.items,
                onTap: _openDetail,
                hasMore: _list.hasMore,
                loadingMore: _list.loading,
                loadMoreFailed: _list.error != null,
                onRetryMore: _list.retryMore,
                topPadding: AppSpace.normal,
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Thanh lọc có gì để hiện: menu Nguồn (khi có hơn một nguồn để chọn) hoặc
  /// bất kỳ điều khiển lọc nào nhóm nguồn đang gom làm được.
  bool get _showFilterBar => _homeScope.choices.length > 1 || _can.hasAnyFilter;

  Widget _filterBar() {
    final can = _can;
    return Container(
      color: context.palette.windowBg,
      alignment: Alignment.centerLeft,
      child: PillBar(
        padding: EdgeInsets.symmetric(
          horizontal: _gutter(context),
          vertical: AppSpace.normal,
        ),
        children: [
          if (_homeScope.choices.length > 1)
            SourceMenuPill(
              choices: _homeScope.choices,
              only: _homeScope.only,
              onSelected: (s) => _applyScope(s, _filter),
            ),
          if (can.sorts.length > 1) ..._sortPills(),
          if (can.typeFilter) ..._typePills(),
          if (can.categoryFilter && _categories.isNotEmpty) ..._genrePills(),
          if (can.countryFilter && _countries.isNotEmpty) _countryPill(),
          if (can.yearFilter) _yearPill(),
        ],
      ),
    );
  }

  Widget _activeFilterStrip(List<({String label, VoidCallback clear})> active) {
    final gutter = _gutter(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(gutter, 0, AppSpace.tight, AppSpace.tight),
      child: Row(
        children: [
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final f in active) ...[
                    ActiveFilterChip(label: f.label, onClear: f.clear),
                    const SizedBox(width: 6),
                  ],
                ],
              ),
            ),
          ),
          if (active.length > 1)
            TextButton.icon(
              onPressed: _clearAllFilters,
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 8),
              ),
              icon: const Icon(Icons.filter_alt_off_outlined, size: 16),
              label: Text(
                'Xoá tất cả',
                style: Theme.of(context).textTheme.labelSmall,
              ),
            ),
        ],
      ),
    );
  }

  void _openDetail(Movie movie) {
    Navigator.of(context).push(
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

  void _openSearch() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) =>
            SearchPage(api: widget.api, pool: widget.pool, prefs: widget.prefs),
      ),
    );
  }
}

/// Header ghim thanh lọc. Chiều cao cố định nên nó không nhảy khi số pill đổi
/// (nguồn mới trả ít thể loại hơn).
class _FilterBarDelegate extends SliverPersistentHeaderDelegate {
  final Widget child;
  final double height;
  final Color background;

  const _FilterBarDelegate({
    required this.child,
    required this.height,
    required this.background,
  });

  @override
  double get minExtent => height;

  @override
  double get maxExtent => height;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlaps) =>
      // Nền đục: pill trong suốt để lộ poster chạy phía dưới khi cuộn thì thanh
      // lọc đọc thành một mớ chữ chồng ảnh.
      ColoredBox(
        color: background,
        child: SizedBox(height: height, child: child),
      );

  @override
  bool shouldRebuild(_FilterBarDelegate old) =>
      child != old.child ||
      height != old.height ||
      background != old.background;
}
