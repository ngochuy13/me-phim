import '../movie_api.dart';

/// Kho facade theo nguồn: mỗi `MovieSource.id` một [MovieApi] dựng sẵn.
///
/// Trang chủ và tìm kiếm đọc **cùng lúc** cả chục nguồn, nên chỗ giữ facade
/// phải là một: dựng lại facade là dựng lại `http.Client` và mất sạch bộ nhớ
/// đệm của nguồn đó.
///
/// [primary] là facade của nguồn **đang chọn** — trả thẳng ra chứ không nhân
/// bản, để nguồn đó chỉ có một client và một bộ nhớ đệm duy nhất.
class SourceApiPool {
  // ignore: prefer_initializing_formals — tham số public, field private
  SourceApiPool({required MovieApi primary}) : _primary = primary;

  MovieApi _primary;

  final Map<String, MovieApi> _apis = {};

  /// Đổi nguồn đang chọn: facade chính trỏ sang nguồn khác, nên bản dựng riêng
  /// cho nguồn đó (nếu có) phải bỏ đi, kẻo hai facade cùng một nguồn chạy song
  /// song với hai bộ nhớ đệm lệch nhau.
  void rebind(MovieApi primary) {
    _primary = primary;
    _apis.remove(primary.source.id)?.dispose();
  }

  /// Facade của [source]. Đây là lối vào **chuẩn**: người gọi đã cầm sẵn
  /// `MovieSource` thì không việc gì phải đi vòng qua id rồi tra ngược lại —
  /// tra ngược là chỗ id lạ bị lùi về nguồn mặc định (xem [of]).
  MovieApi forSource(MovieSource source) {
    if (source.id == _primary.source.id) return _primary;
    return _apis.putIfAbsent(source.id, () => _build(source));
  }

  /// Facade theo [sourceId] — cho nơi chỉ còn cái id (bản ghi "Đang xem" lưu
  /// trên đĩa, `Movie.sourceId` đọc lên từ cache feed).
  ///
  /// Id rỗng = bản của nguồn đang chọn (đường một-nguồn cũ). Id lạ (nguồn đã gỡ
  /// khỏi bản build) lùi về nguồn mặc định theo `SourceRegistry.byId` — **chỉ**
  /// dùng khi thật sự không có `MovieSource` trong tay.
  MovieApi of(String sourceId) {
    if (sourceId.isEmpty) return _primary;
    return forSource(SourceRegistry.byId(sourceId));
  }

  MovieApi _build(MovieSource source) => MovieApi(source: source);

  /// Giải phóng mọi facade phụ. **Không** đụng facade chính — nó thuộc về app,
  /// không thuộc về kho này.
  void dispose() {
    for (final api in _apis.values) {
      api.dispose();
    }
    _apis.clear();
  }
}
