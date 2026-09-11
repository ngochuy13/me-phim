import 'package:flutter/widgets.dart';

/// Loader mỗi trang — trả list thô (chưa dedup).
typedef PaginatedPageLoader<T> = Future<List<T>> Function(int page);

/// Điều khiển phân trang dùng chung cho các màn danh sách (Phim mới, Tìm kiếm).
///
/// Trước đây mỗi màn tự chép lại `_page` / `_loading` / `_hasMore` / listener
/// cuộn, và mỗi bản chép thiếu một thứ khác nhau:
///
/// - **Không dedup**: nguồn trả trùng phim giữa hai trang thì lưới hiện hai ô
///   y hệt nhau.
/// - **Nuốt lỗi tải thêm**: `catch (_) => _loadingMore = false` mà `hasMore`
///   vẫn `true`, nên mỗi lần chạm đáy lại gọi lại API đang hỏng — vòng lặp câm,
///   người dùng chỉ thấy spinner quay mãi. Ở đây lỗi được **giữ lại** trong
///   [error] và [hasMore] chỉ mở lại khi có ai đó bấm thử lại.
/// - **Kết quả cũ ghi đè kết quả mới**: đổi bộ lọc nhanh hai lần thì lượt đầu
///   về sau và thắng. [reset] bump "thế hệ", lượt cũ tự bị bỏ.
///
/// Màn giữ side-effect riêng (ghi feed-cache, prefetch poster…) qua hook
/// [onPageLoaded] / [onFirstPageReplaced].
class PaginatedListController<T> extends ChangeNotifier {
  final PaginatedPageLoader<T> loadPage;

  /// null => không dedup; không thì bỏ phần tử trùng id.
  final Object? Function(T item)? idOf;

  final ScrollController scroll = ScrollController();
  final List<T> items = [];
  final Set<Object?> _seen = {};

  /// Chạy sau khi một trang đổ vào [items] thành công. `page` = số trang vừa đổ
  /// (1-based); `list` = list thô API trả về.
  void Function(int page, List<T> list)? onPageLoaded;

  /// Chạy sau khi [replaceFirstPage] thay [items] bằng trang-1.
  void Function(List<T> list)? onFirstPageReplaced;

  int _page = 1;
  bool _loading = false;
  bool _hasMore = true;
  Object? _error;
  int _generation = 0;
  bool _disposed = false;

  PaginatedListController({
    required this.loadPage,
    this.idOf,
    this.onPageLoaded,
    this.onFirstPageReplaced,
  });

  int get page => _page;
  bool get loading => _loading;
  bool get hasMore => _hasMore;

  /// Lỗi của lần tải **thêm** gần nhất (trang ≥ 2). Trang đầu do màn tự giữ để
  /// còn vẽ được ErrorView toàn màn.
  Object? get error => _error;

  bool get isEmpty => items.isEmpty;

  /// Lượt tải này còn là lượt đang hiển thị không.
  bool isCurrent(int generation) => generation == _generation;

  /// Mở lắng nghe cuộn — gọi trong `initState` của màn.
  void start() => scroll.addListener(_onScroll);

  bool get disposed => _disposed;

  @override
  void notifyListeners() {
    // Request đang bay có thể quay về sau khi màn đã dispose — notify lên một
    // ChangeNotifier đã dispose sẽ ném assertion.
    if (_disposed) return;
    super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    scroll.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!scroll.hasClients) return;
    if (scroll.position.pixels >= scroll.position.maxScrollExtent - 400) {
      loadMore();
    }
  }

  /// Bắt đầu lượt mới (xoá list, về trang 1, bump thế hệ).
  int reset({bool hasMore = true}) {
    final gen = ++_generation;
    items.clear();
    _seen.clear();
    _page = 1;
    _hasMore = hasMore;
    _error = null;
    _loading = false;
    notifyListeners();
    return gen;
  }

  /// Thử lại đúng trang vừa hỏng — xoá lỗi, mở lại [hasMore] rồi gọi tiếp.
  Future<void> retryMore() async {
    if (_error == null) return;
    _error = null;
    _hasMore = true;
    notifyListeners();
    await loadMore();
  }

  /// Tải thêm một trang. [force] bỏ qua guard `loading` khi màn muốn chạy ngay
  /// dù request cũ còn bay (đổi từ khoá) — request cũ đã bị thế hệ mới coi là
  /// hết hạn nên không ghi đè được. Trả list thô vừa đổ, hoặc null.
  Future<List<T>?> loadMore({bool force = false}) async {
    // `_error != null` chặn vòng lặp gọi-lại-API-đang-hỏng mỗi lần chạm đáy;
    // chỉ `retryMore` mới mở lại.
    if ((_loading && !force) || !_hasMore || _error != null) return null;
    final generation = _generation;
    final pageAtCall = _page;
    _loading = true;
    notifyListeners();
    try {
      final list = await loadPage(pageAtCall);
      if (!isCurrent(generation)) return null;
      final fresh = idOf == null
          ? list
          : list.where((x) => _seen.add(idOf!(x))).toList();
      items.addAll(fresh);
      // Hết khi lượt không mang về mục nào mới: rỗng, hoặc toàn mục đã thấy
      // (nguồn quay vòng về trang đầu khi hết). **Không** suy "hết" từ lượt
      // ngắn: controller không biết cỡ trang của nguồn (ophim 24, mamphim 20,
      // nguồn metadata mỗi nơi một kiểu), còn trang chủ gom đa nguồn thì lượt
      // nào cũng ngắn vì phim chưa xem được đã bị lọc bỏ — từng đóng dấu
      // "Đã hết 12 phim" như thế.
      _hasMore = fresh.isNotEmpty;
      _page++;
      _error = null;
      notifyListeners();
      onPageLoaded?.call(pageAtCall, fresh);
      return list;
    } catch (e) {
      if (isCurrent(generation)) {
        _error = e;
        notifyListeners();
      }
      return null;
    } finally {
      // Chỉ lượt mới nhất được xoá cờ loading; lượt cũ để nguyên vì lượt mới
      // đã tự đặt lại cờ cho chính nó.
      if (isCurrent(generation) && _loading) {
        _loading = false;
        notifyListeners();
      }
    }
  }

  /// Gạn sẵn items từ cache (render ngay khi mở app), coi như trang-1 đã nạp:
  /// cuộn tới đáy thì tải trang 2. Không bump thế hệ.
  void primeFromCache(List<T> list, {bool hasMore = true}) {
    items
      ..clear()
      ..addAll(list);
    _seen
      ..clear()
      ..addAll(idOf == null ? const <Object?>[] : list.map(idOf!));
    _page = 2;
    _hasMore = hasMore;
    _error = null;
    _loading = false;
    notifyListeners();
  }

  /// Thay [items] bằng trang-1 (pull-to-refresh / revalidate ngầm): **không**
  /// clear trước nên lưới không nháy về khung xương và giữ được vị trí cuộn.
  /// Ném lại lỗi để màn tự quyết hiện ErrorView hay chỉ nuốt im.
  Future<void> replaceFirstPage() async {
    final generation = ++_generation;
    final list = await loadPage(1);
    if (!isCurrent(generation)) return;
    items
      ..clear()
      ..addAll(list);
    _seen
      ..clear()
      ..addAll(idOf == null ? const <Object?>[] : list.map(idOf!));
    _page = 2;
    _hasMore = list.isNotEmpty;
    _error = null;
    _loading = false;
    notifyListeners();
    onFirstPageReplaced?.call(list);
  }
}
