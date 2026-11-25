import 'dart:convert';

import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:shared_preferences/shared_preferences.dart';

import '../models/category.dart';
import 'api_types.dart';
import 'feed_cache.dart';
import 'json.dart';
import 'local_watching.dart';
import 'search_history.dart';
import 'source/movie_source.dart';
import 'source/source_registry.dart';
import 'sync/sync_store.dart';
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
  static const _kHomeSource = 'home_source';
  static const _kPlaybackRate = 'playback_rate';
  static const _kAutoplayNext = 'autoplay_next';
  static const _kHiddenSources = 'hidden_sources';
  static const _kHiddenSourcesAt = 'hidden_sources_at';

  // ----- Đồng bộ nhiều máy -----
  //
  // Chỉ giữ *trạng thái* đồng bộ (mã, phiên, lần chạy cuối). Dữ liệu đem đồng
  // bộ vẫn là các kho ở trên, gói lại bởi `BackupService`.

  late final SyncStore sync = SyncStore(_sp);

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

  /// Báo mỗi lần tập nguồn đang bật thay đổi (bấm công tắc, hoặc một vòng đồng
  /// bộ nền kéo về trạng thái từ máy khác).
  ///
  /// Cần thiết vì khung app giữ các tab trong `IndexedStack`: tắt một nguồn ở
  /// tab Nguồn **không** dựng lại trang chủ, nên nếu trang chủ không nghe ai cả
  /// thì nó cứ gom đúng tập nguồn nó chụp lúc mở, cho tới khi khởi động lại app.
  final ValueNotifier<int> activeSourcesRevision = ValueNotifier(0);

  /// Các nguồn **đang bật** — cả danh bạ trừ nguồn đã tắt.
  ///
  /// Đây là phạm vi trang chủ và tìm kiếm gom dữ liệu: tắt một nguồn nghĩa là
  /// "đừng lấy phim ở đây nữa", không chỉ là dọn cho danh sách chọn nguồn gọn
  /// mắt. Nguồn đang chọn luôn có mặt (nó không tắt được, xem
  /// [setSourceHidden]) nên danh sách không bao giờ rỗng.
  List<MovieSource> get activeSources {
    final hidden = hiddenSources;
    return [
      for (final s in SourceRegistry.all)
        if (!hidden.contains(s.id)) s,
    ];
  }

  /// Nguồn đang bật gom vào **trang chủ và tìm kiếm chung** — trừ nhóm có tab
  /// riêng ([SourceRegistry.aiAnimation]). Nguồn đang chọn vẫn luôn có mặt:
  /// người dùng tự chọn nó làm nguồn chính thì phải thấy phim của nó.
  List<MovieSource> get feedSources {
    final current = source.id;
    return [
      for (final s in activeSources)
        if (s.id == current || !SourceRegistry.aiAnimation.contains(s)) s,
    ];
  }

  /// Nguồn hoạt hình AI đang bật — phạm vi của tab "Hoạt hình AI".
  List<MovieSource> get aiAnimationSources => [
    for (final s in activeSources)
      if (SourceRegistry.aiAnimation.contains(s)) s,
  ];

  /// Giấu / hiện lại một nguồn. Không bao giờ giấu được nguồn **đang dùng**:
  /// giấu nó xong là mất luôn đường đổi sang nguồn khác. Trả về `false` khi
  /// không có gì đổi.
  Future<bool> setSourceHidden(String id, bool hidden) async {
    if (hidden && id == source.id) return false;
    final next = hiddenSources;
    if (hidden ? !next.add(id) : !next.remove(id)) return false;
    // Đóng dấu cả lúc giấu **lẫn** lúc hiện lại: dấu của lượt hiện lại chính là
    // thứ chặn máy kia giấu nó lại ở lượt nhập sau.
    final stamps = hiddenSourcesAt;
    final now = DateTime.now().millisecondsSinceEpoch;
    final prev = stamps[id] ?? 0;
    // Hai thao tác trong cùng một mili-giây vẫn phải xếp được thứ tự, không thì
    // luật "hoà thì giấu thắng" nuốt mất lượt hiện lại vừa bấm.
    await _writeHidden(next, {...stamps, id: now > prev ? now : prev + 1});
    return true;
  }

  /// Dấu thời gian lần đổi trạng thái gần nhất của **từng** nguồn (id -> mili
  /// giây). Có mặt trong file sao lưu để trộn theo kiểu ai-ra-tay-sau-thắng.
  Map<String, int> get hiddenSourcesAt {
    final raw = _sp.getString(_kHiddenSourcesAt);
    if (raw == null || raw.isEmpty) return const {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return const {};
      return {
        for (final e in decoded.entries)
          if (_stamp(e.value) > 0) '${e.key}': _stamp(e.value),
      };
    } on FormatException {
      return const {}; // dữ liệu hỏng thì coi như chưa có dấu, đừng làm sập app
    }
  }

  Future<void> _writeHidden(Set<String> ids, Map<String, int> stamps) async {
    await _sp.setStringList(_kHiddenSources, ids.toList()..sort());
    final clean = <String, int>{
      for (final e in stamps.entries)
        if (e.value > 0) e.key: e.value,
    };
    await _sp.setString(
      _kHiddenSourcesAt,
      jsonEncode({for (final k in clean.keys.toList()..sort()) k: clean[k]}),
    );
    // Mọi đường ghi (bấm công tắc lẫn trộn từ đồng bộ) đều đi qua đây, nên đây
    // là chỗ duy nhất phải bắn tín hiệu.
    activeSourcesRevision.value++;
  }

  /// Trộn danh sách giấu từ gói tuỳ chọn của máy khác. Trả về **số nguồn đổi
  /// trạng thái**.
  ///
  /// Trộn theo dấu thời gian **từng id**, không phải cả danh sách: hai máy giấu
  /// hai nguồn khác nhau thì giữ cả hai, còn giấu/hiện cùng một nguồn thì bên ra
  /// tay sau thắng. Hoà (cả hai cùng chưa có dấu — file của bản app cũ) thì
  /// *giấu* thắng: bên kia biết nguồn đã chết, máy này chỉ là chưa nghe tin.
  Future<int> mergeHiddenSources(JsonMap settings) async {
    final rawIds = settings['hiddenSources'];
    if (rawIds is! List) return 0;
    final remote = rawIds
        .map((e) => e.toString().trim())
        .where((e) => e.isNotEmpty)
        .toSet();
    final rawAt = settings['hiddenSourcesAt'];
    final remoteAt = <String, int>{
      if (rawAt is Map)
        for (final e in rawAt.entries)
          if (_stamp(e.value) > 0) '${e.key}': _stamp(e.value),
    };

    final local = hiddenSources;
    final localAt = hiddenSourcesAt;
    final ids = {...local, ...remote, ...localAt.keys, ...remoteAt.keys};

    final merged = <String>{};
    final mergedAt = <String, int>{};
    var changed = 0;
    for (final id in ids) {
      final lAt = localAt[id] ?? 0;
      final rAt = remoteAt[id] ?? 0;
      final lHidden = local.contains(id);
      final rHidden = remote.contains(id);
      final takeRemote = rAt > lAt || (rAt == lAt && rHidden);
      final hidden = takeRemote ? rHidden : lHidden;
      if (hidden) merged.add(id);
      final at = takeRemote ? rAt : lAt;
      if (at > 0) mergedAt[id] = at;
      if (hidden != lHidden) changed++;
    }
    // Không đổi gì thì đừng ghi — giữ nguyên trạng để lượt nhập lại cùng file
    // không báo có thay đổi.
    if (changed == 0 && mergedAt.length == localAt.length) return 0;
    await _writeHidden(merged, mergedAt);
    return changed;
  }

  static int _stamp(Object? v) => switch (v) {
    final int v => v,
    final num v => v.toInt(),
    final String v => int.tryParse(v) ?? 0,
    _ => 0,
  };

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

  /// Nguồn duy nhất trang chủ đang lọc theo; rỗng = gom mọi nguồn.
  ///
  /// Tách khỏi [filter] vì `MovieFilter` đi thẳng xuống từng nguồn, còn "chỉ
  /// nguồn nào" là chuyện của lớp gom — nguồn không cần biết.
  String get homeSourceId => _sp.getString(_kHomeSource) ?? '';

  Future<void> saveHomeSourceId(String id) => _sp.setString(_kHomeSource, id);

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

  // ----- Tự phát tập sau -----

  /// Sau khi hết một tập, có tự động mở tập tiếp theo không. Mặc định tắt —
  /// đang xem cùng người khác mà máy tự nhảy tập là mất kiểm soát; bật thì đổi
  /// [onCompleted] từ snackbar mời sang phát liền.
  bool get autoplayNext => _sp.getBool(_kAutoplayNext) ?? false;
  Future<void> saveAutoplayNext(bool value) =>
      _sp.setBool(_kAutoplayNext, value);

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
    'hiddenSourcesAt': hiddenSourcesAt,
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
      final ids = hidden
          .map((e) => e.toString().trim())
          .where((e) => e.isNotEmpty)
          .toSet();
      final rawAt = data['hiddenSourcesAt'];
      final at = <String, int>{
        if (rawAt is Map)
          for (final e in rawAt.entries)
            if (_stamp(e.value) > 0) '${e.key}': _stamp(e.value),
      };
      // Id nào file không kèm dấu thì đóng dấu "bây giờ": lượt đè mà không có
      // dấu là thua ngay lượt nhập kế, file cũ của máy kia kéo lại trạng thái cũ.
      final now = DateTime.now().millisecondsSinceEpoch;
      await _writeHidden(ids, {for (final id in ids) id: at[id] ?? now});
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
