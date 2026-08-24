import '../models/category.dart';

/// Lỗi có thông điệp thân thiện để hiển thị cho người dùng.
class ApiException implements Exception {
  final String message;
  final int? statusCode;
  const ApiException(this.message, {this.statusCode});

  @override
  String toString() => message;
}

/// Cách sắp xếp danh sách phim. Nguồn khai những kiểu nó làm được trong
/// `SourceCapabilities.sorts` rồi tự map sang tham số backend — UI chỉ hiện đúng
/// phần nguồn làm được.
enum SortOption {
  latest('Mới cập nhật'),
  newest('Phim mới'),
  mostViewed('Xem nhiều');

  const SortOption(this.label);
  final String label;
}

/// Bộ lọc cho màn Phim mới: sắp xếp + loại phim + thể loại + quốc gia + năm.
/// Danh sách thể loại/quốc gia lấy động từ backend đang chọn; nguồn thiếu khả
/// năng nào thì UI ẩn control đó đi.
class MovieFilter {
  final SortOption sort;
  final Category category;
  final Category country;
  final int year;

  /// Loại phim: 0 = tất cả, 1 = phim lẻ, 2 = phim bộ.
  final int type;

  const MovieFilter({
    this.sort = SortOption.latest,
    this.category = kAllCategories,
    this.country = kAllCountries,
    this.year = 0,
    this.type = 0,
  });

  bool get hasAnyFilter =>
      type > 0 || category.id.isNotEmpty || country.id.isNotEmpty || year > 0;

  MovieFilter copyWith({
    SortOption? sort,
    Category? category,
    Category? country,
    int? year,
    int? type,
  }) => MovieFilter(
    sort: sort ?? this.sort,
    category: category ?? this.category,
    country: country ?? this.country,
    year: year ?? this.year,
    type: type ?? this.type,
  );
}
