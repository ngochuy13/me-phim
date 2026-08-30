import 'package:shared_preferences/shared_preferences.dart';

import '../models/category.dart';
import 'api_types.dart';
import 'feed_cache.dart';
import 'json.dart';
import 'local_watching.dart';
import 'search_history.dart';
import 'source/movie_source.dart';
import 'source/source_registry.dart';
import 'watch_progress.dart';

/// Lưu/đọc tuỳ chọn người dùng (nguồn đang chọn, bộ lọc) qua [SharedPreferences].
class Prefs {
  Prefs._(this._sp);

  final SharedPreferences _sp;

  static const _kSource = 'movie_source';
  static const _kSort = 'filter_sort';
  static const _kCategoryId = 'filter_category_id';
  static const _kCategoryName = 'filter_category_name';
  static const _kCountryId = 'filter_country_id';
  static const _kCountryName = 'filter_country_name';
  static const _kYear = 'filter_year';
  static const _kType = 'filter_type';
  static const _kPlaybackRate = 'playback_rate';
  static const _kHiddenSources = 'hidden_sources';

  static Future<Prefs> load() async {
    final sp = await SharedPreferences.getInstance();
    return Prefs._(sp);
  }

  // ----- Nguồn phim -----

  MovieSource get source => SourceRegistry.byId(_sp.getString(_kSource));

  Future<void> saveSource(MovieSource s) => _sp.setString(_kSource, s.id);

  /// Id các nguồn người dùng đã giấu khỏi danh sách chọn nguồn.
  Set<String> get hiddenSources =>
      (_sp.getStringList(_kHiddenSources) ?? const []).toSet();

  /// Giấu / hiện lại một nguồn. Không bao giờ giấu được nguồn **đang dùng**:
  /// giấu nó xong là mất luôn đường đổi sang nguồn khác. Trả về `false` khi
  /// không có gì đổi.
  Future<bool> setSourceHidden(String id, bool hidden) async {
    if (hidden && id == source.id) return false;
    final next = hiddenSources;
    if (hidden ? !next.add(id) : !next.remove(id)) return false;
    await _sp.setStringList(_kHiddenSources, next.toList()..sort());
    return true;
  }

  /// Các nguồn hiện ra ở màn chọn nguồn. Nguồn đang dùng luôn có mặt kể cả khi
  /// nằm trong danh sách giấu — xảy ra thật khi phục hồi sao lưu của máy khác.
  List<MovieSource> get visibleSources {
    final hidden = hiddenSources;
    final current = source;
    return [
      for (final s in SourceRegistry.all)
        if (s.id == current.id || !hidden.contains(s.id)) s,
    ];
  }

  // ----- Bộ lọc màn Phim mới -----

  MovieFilter get filter => MovieFilter(
    sort:
        _enumByName(SortOption.values, _sp.getString(_kSort)) ??
        SortOption.latest,
    category: _category(_kCategoryId, _kCategoryName, kAllCategories),
    country: _category(_kCountryId, _kCountryName, kAllCountries),
    year: _sp.getInt(_kYear) ?? 0,
    type: _sp.getInt(_kType) ?? 0,
  );

  Future<void> saveFilter(MovieFilter f) async {
    await _sp.setString(_kSort, f.sort.name);
    await _sp.setString(_kCategoryId, f.category.id);
    await _sp.setString(_kCategoryName, f.category.name);
    await _sp.setString(_kCountryId, f.country.id);
    await _sp.setString(_kCountryName, f.country.name);
    await _sp.setInt(_kYear, f.year);
    await _sp.setInt(_kType, f.type);
  }

  Category _category(String idKey, String nameKey, Category fallback) {
    final id = _sp.getString(idKey) ?? '';
    if (id.isEmpty) return fallback;
    return Category(
      id: id,
      name: _sp.getString(nameKey) ?? fallback.name,
      slug: '',
    );
  }

  // ----- Tốc độ phát -----

  double get playbackRate => _sp.getDouble(_kPlaybackRate) ?? 1.0;
  Future<void> savePlaybackRate(double rate) =>
      _sp.setDouble(_kPlaybackRate, rate);

  // ----- Lịch sử tìm kiếm -----

  late final SearchHistoryStore searchHistory = SearchHistoryStore(_sp);

  // ----- Store tiến độ / danh sách xem -----

  late final WatchProgressStore watchProgress = WatchProgressStore(_sp);
  late final LocalWatchingStore localWatching = LocalWatchingStore(_sp);

  // ----- Cache feed khởi động nhanh -----

  late final FeedCache feedCache = FeedCache(_sp);

  // ----- Xuất / nhập tuỳ chọn (sao lưu) -----

  /// Gói tuỳ chọn máy này thành map — để đóng gói vào file sao lưu.
  Map<String, dynamic> exportSettings() => {
    'source': _sp.getString(_kSource),
    'filter': {
      'sort': _sp.getString(_kSort),
      'categoryId': _sp.getString(_kCategoryId),
      'categoryName': _sp.getString(_kCategoryName),
      'countryId': _sp.getString(_kCountryId),
      'countryName': _sp.getString(_kCountryName),
      'year': _sp.getInt(_kYear),
      'type': _sp.getInt(_kType),
    },
    'playbackRate': _sp.getDouble(_kPlaybackRate),
    'hiddenSources': hiddenSources.toList()..sort(),
  };

  /// Đè tuỳ chọn từ file sao lưu. Đây là phần **đè** — máy khác có thể khác
  /// kiểu xem nên chỉ gọi sau khi người dùng xác nhận (xem luồng nhập).
  Future<void> restoreSettings(JsonMap data) async {
    final s = data['source'];
    if (s is String && SourceRegistry.byId(s).id == s) {
      await _sp.setString(_kSource, s);
    }
    // Khoá thiếu (file của bản app cũ) thì giữ nguyên danh sách đang có.
    final hidden = data['hiddenSources'];
    if (hidden is List) {
      final ids =
          hidden
              .map((e) => e.toString().trim())
              .where((e) => e.isNotEmpty)
              .toSet()
              .toList()
            ..sort();
      await _sp.setStringList(_kHiddenSources, ids);
    }
    final f = data['filter'];
    if (f is Map) {
      final fm = JsonMap.from(f);
      if (fm['sort'] is String) {
        await _sp.setString(_kSort, fm['sort'] as String);
      }
      if (fm['categoryId'] is String) {
        await _sp.setString(_kCategoryId, fm['categoryId'] as String);
      }
      if (fm['categoryName'] is String) {
        await _sp.setString(_kCategoryName, fm['categoryName'] as String);
      }
      if (fm['countryId'] is String) {
        await _sp.setString(_kCountryId, fm['countryId'] as String);
      }
      if (fm['countryName'] is String) {
        await _sp.setString(_kCountryName, fm['countryName'] as String);
      }
      if (fm['year'] is num) {
        await _sp.setInt(_kYear, (fm['year'] as num).toInt());
      }
      if (fm['type'] is num) {
        await _sp.setInt(_kType, (fm['type'] as num).toInt());
      }
    }
    final rate = data['playbackRate'];
    if (rate is num) await _sp.setDouble(_kPlaybackRate, rate.toDouble());
  }

  static T? _enumByName<T extends Enum>(List<T> values, String? name) {
    if (name == null) return null;
    for (final v in values) {
      if (v.name == name) return v;
    }
    return null;
  }
}
