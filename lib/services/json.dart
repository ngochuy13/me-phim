/// Một object JSON đã giải mã.
typedef JsonMap = Map<String, dynamic>;

/// Đọc JSON **khoan dung**: mỗi nguồn phim trả kiểu khác nhau cho cùng một ý
/// nghĩa (id lúc số lúc chuỗi, năm lúc `2026` lúc `"2026"`, điểm lúc `8.5` lúc
/// `"8.5"`, ảnh lúc chuỗi lúc mảng object...). Gom về một chỗ để mapper của mọi
/// nguồn dùng chung thay vì mỗi backend tự viết lại `v as num?)?.toInt() ?? 0`.
class Json {
  Json._();

  /// Chuỗi đã trim. `null`/rỗng -> [or].
  static String text(dynamic v, {String or = ''}) {
    final s = v?.toString().trim() ?? '';
    return s.isEmpty ? or : s;
  }

  static int integer(dynamic v, {int or = 0}) {
    if (v is num) return v.toInt();
    if (v is String) return int.tryParse(v) ?? or;
    return or;
  }

  static double decimal(dynamic v, {double or = 0}) {
    if (v is num) return v.toDouble();
    if (v is String) return double.tryParse(v) ?? or;
    return or;
  }

  /// `true`, `"true"`, `1` đều tính là bật.
  static bool flag(dynamic v) =>
      v == true || v == 1 || (v is String && v.toLowerCase() == 'true');

  static DateTime? date(dynamic v) => DateTime.tryParse(v?.toString() ?? '');

  /// Một trường lúc là object, lúc là list object -> quy về một phần tử.
  static dynamic first(dynamic v) {
    if (v is! List) return v;
    return v.isEmpty ? null : v.first;
  }

  /// Chỉ nhận list các object — bỏ qua phần tử lạ thay vì ném lỗi.
  static List<JsonMap> objects(dynamic v) =>
      v is List ? v.whereType<JsonMap>().toList() : const [];

  /// Map từng object của [v] qua [item]. Dùng cho mọi endpoint trả mảng.
  static List<T> list<T>(dynamic v, T Function(JsonMap) item) =>
      objects(v).map(item).toList();

  /// Url http đầu tiên tìm được (chuỗi, `{path}`/`{url}`, hoặc mảng của hai kiểu
  /// đó — ba dạng ảnh đang gặp ở nguồn phim).
  static String? httpUrl(dynamic v) {
    if (v is List) {
      for (final e in v) {
        final url = httpUrl(e);
        if (url != null) return url;
      }
      return null;
    }
    final raw = v is Map ? (v['path'] ?? v['url']) : v;
    final url = raw?.toString() ?? '';
    return url.startsWith('http') ? url : null;
  }
}
