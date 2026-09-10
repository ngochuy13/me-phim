import 'dart:async';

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
import '../widgets/section_header.dart';
import '../widgets/status_views.dart';
import 'detail_page.dart';

/// Màn tìm phim theo tên (endpoint `searchMovies`), gõ tới đâu tìm tới đó.
///
/// Debounce 350ms để khỏi spam mỗi ký tự. Query rỗng thì hiện lịch sử tìm +
/// phim xem nhiều để khởi động nhanh (section tự ẩn khi nguồn không hỗ trợ).
///
/// Phân trang + chống stale-response giao hết cho [PaginatedListController]:
/// mỗi lượt tìm bump "thế hệ", kết quả của từ khoá cũ về sau cũng bị bỏ.
class SearchPage extends StatefulWidget {
  final MovieApi api;

  /// Kho facade theo nguồn — mở phim bằng đúng nguồn nó đến từ.
  final SourceApiPool pool;
  final Prefs prefs;
  const SearchPage({super.key, required this.api,
    required this.pool, required this.prefs});

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  final TextEditingController _controller = TextEditingController();
  final FocusNode _node = FocusNode();

  late final PaginatedListController<Movie> _list;

  late final List<MovieSource> _sources = widget.prefs.activeSources;
  late final AggregatedMovies _aggregated = AggregatedMovies(
    pool: widget.pool,
    sources: _sources,
    preferred: widget.api.source,
  );

  /// Lượt gom của từ khoá hiện tại. Đổi từ khoá là dựng bộ mới: con trỏ trang
  /// của từng nguồn và bộ nhớ "đã phát phim nào" đều thuộc về từ khoá cũ.
  MultiSourceFeed? _feed;

  Timer? _debounce;

  String _query = '';

  /// Cờ của **trang đầu** (khung xương toàn màn + ErrorView toàn màn). Trang
  /// sau do controller giữ riêng vì nó chỉ ảnh hưởng dải chân trang.
  bool _loading = false;
  Object? _error;

  /// Lịch sử từ khoá (mới nhất trước) — bấm chip là tìm lại ngay.
  List<String> _history = const [];

  /// Phim xem nhiều khi query rỗng — gợi ý khám phá, giảm khoảng trống.
  List<Movie> _hot = const [];
  bool _hotLoading = false;

  @override
  void initState() {
    super.initState();
    _list = PaginatedListController<Movie>(
      loadPage: _loadBatch,
      // Cùng một id ở hai nguồn là hai phim khác nhau -> khoá dedup kèm nguồn.
      idOf: (m) => '${m.sourceId}:${m.id}',
    )..start();
    _list.addListener(_onListChanged);
    _reloadHistory();
    _loadHot();
  }

  void _onListChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _list.removeListener(_onListChanged);
    _list.dispose();
    _node.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _reloadHistory() {
    setState(() => _history = widget.prefs.searchHistory.all());
  }

  /// Tải sẵn phim xem nhiều khi query rỗng. Nguồn không hỗ trợ sort "xem nhiều"
  /// thì section tự ẩn — không gọi API vô ích. Lỗi nuốt im: gợi ý không làm
  /// hỏng việc tìm kiếm.
  Future<void> _loadHot() async {
    if (!widget.api.can.sorts.contains(SortOption.mostViewed)) return;
    setState(() => _hotLoading = true);
    try {
      final list = await widget.api.fetchMovies(
        filter: const MovieFilter(sort: SortOption.mostViewed),
        page: 1,
      );
      if (!mounted) return;
      setState(() {
        _hot = list.take(12).toList();
        _hotLoading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _hotLoading = false);
    }
  }

  /// Gõ phím -> chờ 350ms mới gọi API để khỏi spam mỗi ký tự. Không setState
  /// toàn body ở đây: nút xoá (suffix) tự cập nhật qua [ListenableBuilder] theo
  /// _controller nên không phải dựng lại danh sách kết quả cho từng phím.
  void _onChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () => _search(value));
  }

  /// Một lượt kết quả kế tiếp. `page == 1` là tín hiệu "bắt đầu lại" của
  /// [PaginatedListController]; bộ gom giữ con trỏ trang riêng cho từng nguồn.
  Future<List<Movie>> _loadBatch(int page) {
    final feed = _feed;
    if (feed == null) return Future.value(const []);
    if (page == 1) feed.reset();
    return feed.nextBatch();
  }

  /// Bắt đầu lượt tìm mới (hoặc reset khi query rỗng).
  Future<void> _search(String value) async {
    final q = value.trim();
    if (q == _query) return;
    _query = q;
    _feed = q.isEmpty ? null : _aggregated.search(q);
    final gen = _list.reset(hasMore: q.isNotEmpty);
    setState(() {
      _loading = q.isNotEmpty;
      _error = null;
    });
    if (q.isEmpty) return;
    // `force` vì lượt trước có thể còn đang bay; thế hệ mới đã vô hiệu hoá nó.
    await _list.loadMore(force: true);
    if (!mounted || !_list.isCurrent(gen)) return;
    setState(() {
      _loading = false;
      _error = _list.error;
    });
    if (_list.error == null && _list.items.isNotEmpty) {
      await widget.prefs.searchHistory.add(q);
      if (mounted) _reloadHistory();
    }
  }

  /// Chạy lại đúng từ khoá đang có. Phải xoá [_query] trước vì [_search] bỏ qua
  /// lệnh trùng từ khoá — không có dòng này thì nút "Thử lại" bấm không ăn.
  void _retry() {
    final q = _query;
    _query = '';
    _search(q);
  }

  void _submit(String value) {
    _debounce?.cancel();
    _search(value);
  }

  /// Bấm chip lịch sử / nút gợi ý -> điền từ khoá và tìm ngay.
  void _searchFrom(String keyword) {
    _controller.text = keyword;
    _controller.selection = TextSelection.collapsed(offset: keyword.length);
    _focus();
    _submit(keyword);
  }

  void _clearQuery() {
    _controller.clear();
    _debounce?.cancel();
    _search('');
    _focus();
  }

  /// Trả focus về ô nhập sau khi chọn lịch sử (trên mobile bàn phím mất focus
  /// khi bấm chip — đưa lại để người dùng gõ tiếp nếu muốn).
  void _focus() => FocusScope.of(context).requestFocus(_node);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: _searchField()),
      body: ContentWidth(
        child: LayoutBuilder(
          builder: (context, constraints) => _body(constraints.maxWidth),
        ),
      ),
    );
  }

  Widget _searchField() {
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        final text = _controller.text;
        return TextField(
          controller: _controller,
          focusNode: _node,
          autofocus: true,
          textInputAction: TextInputAction.search,
          onChanged: _onChanged,
          onSubmitted: _submit,
          decoration: InputDecoration(
            hintText: 'Tìm phim, anime…',
            prefixIcon: const Icon(Icons.search),
            suffixIcon: text.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Xoá từ khoá',
                    icon: const Icon(Icons.close),
                    onPressed: _clearQuery,
                  ),
            // Bỏ padding dọc mặc định cho vừa AppBar.
            isDense: true,
          ),
        );
      },
    );
  }

  double get _gutter =>
      Breakpoints.isWide(context) ? AppSpace.section : AppSpace.loose;

  Widget _body(double width) {
    // Đang có từ khoá -> hiện kết quả (hoặc trạng thái rỗng/lỗi).
    if (_query.isNotEmpty) return _resultsBody(width);
    return _startBody(width);
  }

  /// Màn khởi động (chưa gõ gì): lịch sử + gợi ý xem nhiều.
  ///
  /// Một mạch cuộn duy nhất bằng sliver. Trước đây phần này là `ListView` lồng
  /// [MoviePosterGrid] — mà lưới đó tự là một viewport dọc, đặt trong ListView
  /// là ném thẳng "Vertical viewport was given unbounded height".
  Widget _startBody(double width) {
    final hasHot = _hotLoading || _hot.isNotEmpty;
    if (_history.isEmpty && !hasHot) {
      return const EmptyView(
        icon: Icons.search,
        message: 'Gõ tên phim để tìm',
        hint: 'Ví dụ: "Doraemon", "Đấu La", "One Piece".',
      );
    }
    return CustomScrollView(
      controller: _list.scroll,
      slivers: [
        if (_history.isNotEmpty) ...[
          SliverToBoxAdapter(child: _header('Gần đây', onClear: _clearHistory)),
          SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: _gutter),
              child: Wrap(
                spacing: AppSpace.normal,
                runSpacing: AppSpace.normal,
                children: [
                  for (final keyword in _history)
                    InputChip(
                      avatar: const Icon(Icons.history, size: 18),
                      label: Text(keyword),
                      onPressed: () => _searchFrom(keyword),
                      // Xoá lẻ từng từ khoá: gõ nhầm một lần không đáng để mất
                      // cả lịch sử.
                      onDeleted: () => _removeHistory(keyword),
                      deleteIcon: const Icon(Icons.close, size: 16),
                      deleteButtonTooltipMessage: 'Xoá "$keyword"',
                    ),
                ],
              ),
            ),
          ),
        ],
        if (_hotLoading) ...[
          SliverToBoxAdapter(child: _header('Xem nhiều')),
          movieGridSkeletonSliver(context: context, width: width),
        ] else if (_hot.isNotEmpty) ...[
          SliverToBoxAdapter(child: _header('Xem nhiều')),
          ...movieGridSlivers(
            context: context,
            width: width,
            movies: _hot,
            onTap: _openDetail,
            hasMore: false,
            showFooter: false,
          ),
          const SliverToBoxAdapter(child: SizedBox(height: AppSpace.section)),
        ],
      ],
    );
  }

  Future<void> _removeHistory(String keyword) async {
    await widget.prefs.searchHistory.remove(keyword);
    if (mounted) _reloadHistory();
  }

  Future<void> _clearHistory() async {
    await widget.prefs.searchHistory.clear();
    if (mounted) _reloadHistory();
  }

  Widget _header(String title, {VoidCallback? onClear, String? trailingText}) =>
      Padding(
        padding: EdgeInsets.symmetric(horizontal: _gutter),
        child: SectionHeader(
          title: title,
          trailingText: trailingText,
          onSeeAll: onClear,
          seeAllLabel: 'Xoá hết',
        ),
      );

  Widget _resultsBody(double width) {
    if (_loading) {
      return const MoviePosterGridPlaceholder(topPadding: AppSpace.normal);
    }
    if (_error != null) {
      return ErrorView(message: ErrorView.friendly(_error!), onRetry: _retry);
    }
    if (_list.isEmpty) {
      return EmptyView(
        icon: Icons.search_off_outlined,
        message: 'Không tìm thấy phim nào cho "$_query"',
        hint: 'Thử từ khoá khác ngắn hơn, hoặc bỏ dấu.',
        action: FilledButton.tonal(
          onPressed: _clearQuery,
          child: const Text('Xoá từ khoá'),
        ),
      );
    }
    return CustomScrollView(
      controller: _list.scroll,
      slivers: [
        SliverToBoxAdapter(
          child: _header(
            'Kết quả',
            // Còn trang sau thì "12 phim" là nói dối — thêm dấu + cho thành
            // "12+ phim" đúng với thứ đang thấy.
            trailingText:
                '${_list.items.length}${_list.hasMore ? '+' : ''} phim',
          ),
        ),
        ...movieGridSlivers(
          context: context,
          width: width,
          movies: _list.items,
          onTap: _openDetail,
          hasMore: _list.hasMore,
          loadingMore: _list.loading,
          loadMoreFailed: _list.error != null,
          onRetryMore: _list.retryMore,
        ),
      ],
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
