import '../../models/category.dart';
import '../../models/episode.dart';
import '../api_types.dart';

/// Tập của một nguồn phát bằng gì.
enum Playback {
  /// Link m3u8/mp4 — màn phát media_kit.
  hls,

  /// Id video YouTube — trình phát nhúng chính chủ của YouTube (phát m3u8 của
  /// YouTube trực tiếp là trái điều khoản và hỏng liên tục).
  youtube,
}

/// Những gì một nguồn phim **làm được**, khai báo một lần thay vì rải cờ
/// `supportsX` khắp nơi.
///
/// UI đọc cờ ở đây để ẩn/hiện điều khiển, nên nguồn mới chỉ cần khai đúng khả
/// năng của mình là màn hình tự thích ứng — không phải sửa widget.
///
/// Mặc định là "làm được", vì đa số nguồn có đủ; nguồn thiếu gì thì tắt cờ đó.
class SourceCapabilities {
  /// Có link phát được không. Mặc định `true` vì đa số nguồn phim phát được —
  /// nguồn **metadata thuần** (OMDb) tắt để UI ẩn play bar/danh sách tập, tránh
  /// hiện nút phát chết.
  final bool streams;

  /// Tìm phim theo từ khoá.
  final bool search;

  /// Có loại phim lẻ / phim bộ (dùng để gom "mới cập nhật" phim bộ).
  final bool hasSeries;

  /// Lọc theo thể loại (màn Phim mới).
  final bool categoryFilter;

  /// Lọc theo quốc gia (màn Phim mới).
  final bool countryFilter;

  /// Lọc theo năm (màn Phim mới).
  final bool yearFilter;

  /// Lọc theo loại phim (lẻ / bộ) (màn Phim mới).
  final bool typeFilter;

  /// Các kiểu sắp xếp nguồn làm được. Một mục -> UI ẩn hẳn menu sắp xếp.
  final List<SortOption> sorts;

  /// Có lời thuyết minh tiếng Việt (màn chi tiết).
  final bool dubVi;

  /// Có phụ đề tiếng Việt (màn chi tiết).
  final bool subtitleVi;

  /// Tập của nguồn phát bằng gì — quyết định mở màn phát nào.
  final Playback playback;

  /// Tiến độ / "Đang xem" khoá theo **id tập** thay vì (mùa, số thứ tự).
  ///
  /// Bật cho nguồn mà thứ tự tập có thể đổi: YouTube tìm thêm phần cũ thì phần
  /// đó chèn lên đầu, số thứ tự của mọi phần sau bị đẩy lùi. Nguồn khác giữ
  /// khoá số thứ tự — id tập của chúng khác nhau giữa các server phát.
  final bool episodeKeyById;

  const SourceCapabilities({
    this.streams = true,
    this.search = true,
    this.hasSeries = true,
    this.categoryFilter = true,
    this.countryFilter = true,
    this.yearFilter = true,
    this.sorts = SortOption.values,
    this.dubVi = true,
    this.subtitleVi = true,
    this.playback = Playback.hls,
    this.episodeKeyById = false,
    // Chỉ lọc "loại phim" (lẻ/bộ) khi nguồn phân biệt được phim bộ.
    bool? typeFilter,
  }) : typeFilter = typeFilter ?? hasSeries;

  /// Id của [e] để lưu tiến độ / "Đang xem"; rỗng = khoá theo số thứ tự.
  String episodeIdOf(Episode e) => episodeKeyById ? e.id : '';

  /// Tên [e] để ghi lên thẻ "Đang xem"; rỗng = thẻ tự dựng "Tập N" từ số thứ
  /// tự. Đi cùng [episodeKeyById]: số thứ tự trôi thì "Tập N" vô nghĩa, còn tên
  /// tập của nguồn khác mỗi server một kiểu ("1", "Tập 01", "Full").
  String episodeNameOf(Episode e) => episodeKeyById ? e.name : '';

  /// Màn Phim mới có điều khiển lọc nào để hiện không.
  bool get hasAnyFilter =>
      categoryFilter ||
      countryFilter ||
      yearFilter ||
      typeFilter ||
      sorts.length > 1;
}

/// Gộp khả năng của **một nhóm nguồn** gom chung (trang chủ): điều khiển nào
/// hiện ra khi *có nguồn nào đó* làm được — nguồn không hiểu bộ lọc sẽ tự bị
/// `SourceFilterResolver` loại khỏi lượt gom, không làm hỏng kết quả.
extension SourceCapabilitiesUnion on SourceCapabilities {
  static SourceCapabilities of(Iterable<SourceCapabilities> all) {
    final list = all.toList();
    bool any(bool Function(SourceCapabilities c) flag) => list.any(flag);
    return SourceCapabilities(
      streams: any((c) => c.streams),
      search: any((c) => c.search),
      hasSeries: any((c) => c.hasSeries),
      typeFilter: any((c) => c.typeFilter),
      categoryFilter: any((c) => c.categoryFilter),
      countryFilter: any((c) => c.countryFilter),
      yearFilter: any((c) => c.yearFilter),
      // Giữ thứ tự chuẩn của enum để thanh lọc không nhảy chỗ theo nguồn.
      sorts: [
        for (final s in SortOption.values)
          if (list.any((c) => c.sorts.contains(s))) s,
      ],
      dubVi: any((c) => c.dubVi),
      subtitleVi: any((c) => c.subtitleVi),
    );
  }
}

/// Bộ lọc thu về phần [can] làm được — đổi phạm vi nguồn (vd chọn riêng một
/// nguồn AI chỉ sắp được "mới cập nhật") mà giữ lọc cũ là ra lưới trống.
extension MovieFilterSupport on MovieFilter {
  MovieFilter supportedBy(SourceCapabilities can) => MovieFilter(
    sort: can.sorts.contains(sort) ? sort : SortOption.latest,
    category: can.categoryFilter ? category : kAllCategories,
    country: can.countryFilter ? country : kAllCountries,
    year: can.yearFilter ? year : 0,
    type: can.typeFilter ? type : 0,
  );
}
