import '../movie_api.dart';

/// Phạm vi nguồn của trang chủ — port mô hình "Tất cả nguồn / chỉ một nguồn"
/// của me-truyen-chu.
///
/// Thuần dữ liệu, bất biến: trang chủ dựng một bản mới mỗi khi tập nguồn bật,
/// nguồn chính hay lựa chọn ở menu "Nguồn" đổi.
class HomeScope {
  /// Nguồn của lựa chọn "Tất cả" (`Prefs.feedSources` — không có nhóm có tab
  /// riêng như hoạt hình AI).
  final List<MovieSource> mixed;

  /// Lựa chọn của menu "Nguồn": mọi nguồn đang bật **phát được**. Nguồn chỉ có
  /// metadata (OMDb, Jikan…) chọn riêng là ra trang chủ trống — trang chủ chỉ
  /// hiện phim xem được — nên không đưa vào menu.
  final List<MovieSource> choices;

  /// Nguồn đang lọc riêng; `null` = "Tất cả".
  final MovieSource? only;

  const HomeScope._(this.mixed, this.choices, this.only);

  /// [onlyId] lạ, rỗng hoặc trỏ vào nguồn đã tắt -> "Tất cả": lọc theo nguồn
  /// không còn bật là trang chủ trống không lý do.
  factory HomeScope({
    required List<MovieSource> active,
    required List<MovieSource> mixed,
    required String onlyId,
  }) {
    final choices = [
      for (final s in active)
        if (s.capabilities.streams) s,
    ];
    final only = choices.where((s) => s.id == onlyId).firstOrNull;
    return HomeScope._(mixed, choices, only);
  }

  /// Các nguồn thật sự tham gia lượt gom.
  List<MovieSource> get feed => only == null ? mixed : [only!];

  /// Điều khiển lọc hiện khi có nguồn nào trong [feed] làm được.
  SourceCapabilities get can =>
      SourceCapabilitiesUnion.of([for (final s in feed) s.capabilities]);

  HomeScope select(MovieSource? source) => HomeScope._(
    mixed,
    choices,
    source != null && choices.contains(source) ? source : null,
  );
}
