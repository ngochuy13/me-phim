import '../api_types.dart';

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
    // Chỉ lọc "loại phim" (lẻ/bộ) khi nguồn phân biệt được phim bộ.
    bool? typeFilter,
  }) : typeFilter = typeFilter ?? hasSeries;

  /// Màn Phim mới có điều khiển lọc nào để hiện không.
  bool get hasAnyFilter =>
      categoryFilter ||
      countryFilter ||
      yearFilter ||
      typeFilter ||
      sorts.length > 1;
}
