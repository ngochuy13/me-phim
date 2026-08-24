/// Một giá trị lọc (thể loại / quốc gia / năm…). [id] là khoá mà nguồn dùng để
/// lọc danh sách; [name] để hiển thị.
class Category {
  final String id;
  final String name;
  final String slug;

  const Category({required this.id, required this.name, required this.slug});

  /// Lọc mọi loại tiêu chí khác nhau dùng chung model này; phân biệt theo ngữ
  /// cảnh của nơi gọi (filters của từng loại giữ riêng).
  @override
  bool operator ==(Object other) =>
      other is Category &&
      other.id == id &&
      other.name == name &&
      other.slug == slug;
  @override
  int get hashCode => Object.hash(id, name, slug);
}

/// Mục "Tất cả" (id rỗng = không lọc) cho thể loại.
const Category kAllCategories = Category(
  id: '',
  name: 'Tất cả thể loại',
  slug: '',
);

/// Mục "Tất cả" cho quốc gia.
const Category kAllCountries = Category(
  id: '',
  name: 'Tất cả quốc gia',
  slug: '',
);

/// Mục "Tất cả" cho năm.
const Category kAllYears = Category(id: '', name: 'Tất cả năm', slug: '');
