import 'dart:async';

import 'package:flutter/material.dart';

import '../models/movie.dart';
import '../services/movie_api.dart';
import '../services/prefs.dart';
import '../widgets/movie_poster_grid.dart';
import '../widgets/status_views.dart';
import 'detail_page.dart';

/// Màn tìm phim theo tên (endpoint `searchMovies`), gõ tới đâu tìm tới đó.
///
/// Debounce 350ms để khỏi spam mỗi ký tự. Query rỗng thì hiện lịch sử tìm +
/// phim xem nhiều để khởi động nhanh (section tự ẩn khi nguồn không hỗ trợ).
///
/// Chống stale-response bằng **generation token**: mỗi lượt tìm tăng bộ đếm,
/// request giữ bản sao của nó, kết quả không khớp thế hệ hiện tại thì bỏ — thay
/// vì đoán theo số trang (dễ nhầm khi đổi từ khoá lúc request cũ đang bay).
class SearchPage extends StatefulWidget {
  final MovieApi api;
  final Prefs prefs;
  const SearchPage({super.key, required this.api, required this.prefs});

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  final TextEditingController _controller = TextEditingController();
  final ScrollController _scroll = ScrollController();
  final FocusNode _node = FocusNode();

  Timer? _debounce;

  /// Thế hệ của lượt tìm hiện tại — request cũ (query khác) sẽ bị bỏ kết quả.
  int _generation = 0;

  String _query = '';
  List<Movie> _results = const [];
  final Set<String> _seen = {}; // chống trùng kết quả theo id phim
  bool _loading = false;
  bool _loadingMore = false;
  bool _hasMore = false;
  int _page = 0;
  Object? _error;

  /// Lịch sử từ khoá (mới nhất trước) — bấm chip là tìm lại ngay.
  List<String> _history = const [];

  /// Phim xem nhiều khi query rỗng — gợi ý khám phá, giảm khoảng trống.
  List<Movie> _hot = const [];
  bool _hotLoading = false;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    _reloadHistory();
    _loadHot();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _scroll.removeListener(_onScroll);
    _scroll.dispose();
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

  void _onScroll() {
    if (_scroll.position.pixels >= _scroll.position.maxScrollExtent - 300) {
      _loadMore();
    }
  }

  /// Gõ phím -> chờ 350ms mới gọi API để khỏi spam mỗi ký tự. Không setState
  /// toàn body ở đây: nút xoá (suffix) tự cập nhật qua [ListenableBuilder] theo
  /// _controller nên không phải dựng lại danh sách kết quả cho từng phím.
  void _onChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () => _search(value));
  }

  /// Bắt đầu lượt tìm mới (hoặc reset khi query rỗng). Tăng thế hệ để request
  /// cũ mất hiệu lực, xoá kết quả/cờ và nạp trang đầu (nếu có từ khoá).
  void _search(String value) {
    final q = value.trim();
    if (q == _query) return;
    _generation++;
    _query = q;
    _seen.clear();
    setState(() {
      _results = const [];
      _page = 0;
      _hasMore = q.isNotEmpty;
      _loading = q.isNotEmpty;
      _loadingMore = false;
      _error = null;
    });
    if (q.isEmpty) return;
    _fetchPage(1);
  }

  /// Nạp thêm một trang kết quả. Request giữ [gen] (thế hệ lúc gọi); kết quả
  /// không khớp thế hệ hiện tại thì bỏ — từ khoá đã đổi giữa chừng.
  Future<void> _fetchPage(int page) async {
    final gen = _generation;
    setState(() => _loadingMore = page > 1);
    try {
      final list = await widget.api.searchMovies(_query, page: page);
      if (!mounted || gen != _generation) return;
      // Chỉ thêm phim chưa có — nguồn có thể lặp trang khi hết danh sách.
      final fresh = <Movie>[
        for (final m in list)
          if (_seen.add(m.id)) m,
      ];
      setState(() {
        _results = [..._results, ...fresh];
        _page = page;
        _loading = false;
        _loadingMore = false;
        // Hết khi trang trả 0 phim mới (nguồn quay đầu về trang 1).
        _hasMore = fresh.isNotEmpty;
        _error = null;
      });
      if (page == 1) {
        widget.prefs.searchHistory.add(_query);
      }
    } catch (e) {
      if (!mounted || gen != _generation) return;
      setState(() {
        _loading = false;
        _loadingMore = false;
        _error = e;
      });
    }
  }

  void _loadMore() {
    if (_loading || _loadingMore || !_hasMore) return;
    _fetchPage(_page + 1);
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
  }

  /// Trả focus về ô nhập sau khi chọn lịch sử (trên mobile bàn phím mất focus
  /// khi bấm chip — đưa lại để người dùng gõ tiếp nếu muốn).
  void _focus() => FocusScope.of(context).requestFocus(_node);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: _searchField()),
      body: _body(),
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
                    tooltip: 'Xoá',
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

  Widget _body() {
    // Đang có từ khoá -> hiện kết quả (hoặc trạng thái rỗng/lỗi).
    if (_query.isNotEmpty) return _resultsBody();

    // Query rỗng: lịch sử (nếu có) + gợi ý xem nhiều.
    return ListView(
      controller: _scroll,
      padding: const EdgeInsets.symmetric(vertical: 8),
      children: [
        if (_history.isNotEmpty) ...[
          _sectionHeader('Gần đây', onClear: _clearHistory),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final keyword in _history)
                  ActionChip(
                    avatar: const Icon(Icons.history, size: 18),
                    label: Text(keyword),
                    onPressed: () => _searchFrom(keyword),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],
        _hotSection(),
      ],
    );
  }

  Future<void> _clearHistory() async {
    await widget.prefs.searchHistory.clear();
    _reloadHistory();
  }

  Widget _hotSection() {
    if (_hotLoading) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: Center(child: CircularProgressIndicator(strokeWidth: 2.5)),
      );
    }
    if (_hot.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionHeader('Xem nhiều'),
        MoviePosterGrid(movies: _hot, onTap: _openDetail),
      ],
    );
  }

  Widget _sectionHeader(String title, {VoidCallback? onClear}) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Row(
        children: [
          Text(
            title,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const Spacer(),
          if (onClear != null)
            IconButton(
              tooltip: 'Xoá',
              icon: const Icon(Icons.delete_sweep_outlined, size: 20),
              onPressed: onClear,
            ),
        ],
      ),
    );
  }

  Widget _resultsBody() {
    if (_loading) {
      return const MoviePosterGridPlaceholder(topPadding: 12);
    }
    if (_error != null) {
      return ErrorView(
        message: ErrorView.friendly(_error!),
        onRetry: () => _submit(_controller.text),
      );
    }
    if (_results.isEmpty) {
      return EmptyView(
        icon: Icons.search_off_outlined,
        message: 'Không tìm thấy phim nào cho "$_query"',
        hint: 'Thử từ khoá khác ngắn hơn.',
      );
    }
    return MoviePosterGrid(
      movies: _results,
      onTap: _openDetail,
      controller: _scroll,
      hasMore: _hasMore,
      topPadding: 12,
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
