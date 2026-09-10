import '../../models/category.dart';
import '../../utils/vietnamese.dart';
import '../movie_api.dart';

/// Dịch bộ lọc của trang chủ sang đúng "tiếng" của **một** nguồn.
///
/// Mỗi nguồn có bộ thể loại / quốc gia riêng với id riêng, và làm được những
/// kiểu lọc khác nhau. Đưa thẳng id thể loại của nguồn này sang nguồn kia là ra
/// kết quả sai mà không báo lỗi.
///
/// Nguyên tắc: **nguồn nào không lọc đúng được thì bỏ khỏi lượt gom**, chứ
/// không lặng lẽ trả danh sách chưa lọc.
class SourceFilterResolver {
  const SourceFilterResolver();

  /// Bộ lọc đã dịch cho [api], hoặc `null` khi nguồn không phục vụ được.
  Future<MovieFilter?> resolve(MovieApi api, MovieFilter filter) async {
    final can = api.can;
    if (!can.sorts.contains(filter.sort)) return null;
    if (filter.year > 0 && !can.yearFilter) return null;
    if (filter.type > 0 && !can.typeFilter) return null;

    var out = filter;
    if (filter.category.id.isNotEmpty) {
      if (!can.categoryFilter) return null;
      final mapped = await _like(filter.category, api.fetchCategories);
      if (mapped == null) return null;
      out = out.copyWith(category: mapped);
    }
    if (filter.country.id.isNotEmpty) {
      if (!can.countryFilter) return null;
      final mapped = await _like(filter.country, api.fetchCountries);
      if (mapped == null) return null;
      out = out.copyWith(country: mapped);
    }
    return out;
  }

  /// Mục của nguồn tương ứng với [wanted] — khớp theo **tên đã chuẩn hoá** vì
  /// id là của riêng từng nguồn. `null` khi nguồn không có mục đó.
  Future<Category?> _like(
    Category wanted,
    Future<List<Category>> Function() load,
  ) async {
    final target = foldForMatch(wanted.name);
    if (target.isEmpty) return null;
    final List<Category> all;
    try {
      all = await load();
    } on ApiException {
      return null; // không lấy được danh mục -> không dám đoán, bỏ nguồn
    }
    for (final c in all) {
      if (foldForMatch(c.name) == target) return c;
    }
    return null;
  }
}
