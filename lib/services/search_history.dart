import 'package:shared_preferences/shared_preferences.dart';

/// Lịch sử từ khoá tìm kiếm gần đây — bền qua các phiên, giới hạn 8 mục.
///
/// Mới nhất ở đầu, dedup theo từ khoá (bỏ phần tử trùng, đưa lên đầu). Dùng
/// `List<String>` lưu thẳng bằng SharedPreferences (không cần JSON phức tạp).
class SearchHistoryStore {
  SearchHistoryStore(this._sp);

  final SharedPreferences _sp;

  static const _kKey = 'search_history';
  static const _maxEntries = 8;

  /// Các từ khoá đã tìm, mới nhất trước.
  List<String> all() => (_sp.getStringList(_kKey) ?? []).toList();

  /// Ghi nhận một lượt tìm: dedup + đưa lên đầu + cắt hạn mức.
  Future<void> add(String keyword) async {
    final q = keyword.trim();
    if (q.isEmpty) return;
    final items = all()..remove(q);
    items.insert(0, q);
    if (items.length > _maxEntries) {
      items.removeRange(_maxEntries, items.length);
    }
    await _sp.setStringList(_kKey, items);
  }

  /// Xoá đúng một từ khoá — gõ nhầm một lần thì không phải dọn sạch cả lịch sử.
  Future<void> remove(String keyword) async {
    final items = all();
    if (!items.remove(keyword)) return;
    await _sp.setStringList(_kKey, items);
  }

  /// Xoá hẳn lịch sử.
  Future<void> clear() => _sp.remove(_kKey);
}
