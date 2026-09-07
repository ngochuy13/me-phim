import '../../../models/category.dart';
import '../../../models/episode.dart';
import '../../../models/movie.dart';
import '../../json.dart';
import '../../source/source_mapper.dart';

/// Dịch JSON:API của Kitsu (anime) sang model dùng chung.
///
/// Hình dạng khác hẳn omdb/episodate/cinemeta: mỗi anime bọc trong
/// `{id, type, attributes, relationships}`; attribute chứa mọi metadata.
/// - Tiêu đề: `canonicalTitle` là chuẩn để hiển thị; `titles.en` là tên tiếng
///   Anh (originTitle).
/// - Ảnh: `posterImage`/`coverImage` là **map cỡ ảnh** (tiny..original) — lấy
///   `medium`/`large` rồi fallback các cỡ khác, không phải chuỗi url đơn.
/// - Điểm: `averageRating` thang **0-100** ("83.07") — quy về 10 để nhãn
///   "★ 8.3" cho khớp các nguồn khác (omdb/episodate đều thang 10).
/// - Thể loại KHÔNG nằm trong attributes — là quan hệ `/genres` riêng (tốn thêm
///   request), danh sách/tìm trả mỏng nên để trống, không ném.
class KitsuMapper extends SourceMapper {
  const KitsuMapper();

  /// Bóc một anime từ JSON:API. [indexOf]/[nameOf] để có thể seek khác list.
  static Movie _fromData(
    JsonMap json, {
    String Function(JsonMap)? indexOf,
    String Function(JsonMap)? nameOf,
  }) {
    final attrs = json['attributes'] is JsonMap
        ? (json['attributes'] as JsonMap)
        : const <String, dynamic>{};
    final id = indexOf != null ? indexOf(json) : Json.text(json['id']);
    final poster = _image(attrs['posterImage']);
    return Movie(
      // id Kitsu là số (anime/1376) — khoá bền riêng theo nguồn, không đụng id
      // nguồn khác (mỗi nguồn context riêng).
      id: id,
      slug: Json.text(attrs['slug'], or: id),
      title: nameOf != null ? nameOf(attrs) : _title(attrs),
      originTitle: _originTitle(attrs),
      poster: poster,
      // Nền header dùng cover ảnh ngang; phim thiếu thì về poster (như omdb).
      backdrop: _image(attrs['coverImage'], or: poster),
      year: _year(attrs['startDate']),
      // showType 'TV'/'movie' — movie -> lẻ (1), còn lại (TV/OVA/ONA) -> bộ (2).
      type: Json.text(attrs['showType']).toLowerCase() == 'movie' ? 1 : 2,
      // episodeCount là metadata số tập (không phải danh sách) — đủ cho nhãn.
      episodeTotal: Json.integer(attrs['episodeCount']),
      description: Json.text(attrs['synopsis']),
      // averageRating thang 100 -> quy thang 10 thành nhãn "★ 8.3".
      status: _rating(attrs['averageRating']),
    );
  }

  /// Movie từ danh sách/tìm (mảng `data[]`) — chung shape với chi tiết.
  Movie fromData(JsonMap json) => _fromData(
    json,
    indexOf: (d) => Json.text(d['id']),
    nameOf: (a) => _title(a),
  );

  /// Hợp đồng `SourceMapper.movie` bắt buộc — chi tiết theo id bọc `{data:{}}`
  /// object đơn; loại 2 lớp envelope trước khi dịch.
  @override
  Movie movie(JsonMap json) {
    final inner = json['data'] is JsonMap ? (json['data'] as JsonMap) : json;
    return _fromData(
      inner,
      indexOf: (d) => Json.text(d['id']),
      nameOf: (a) => _title(a),
    );
  }

  /// Bóc mảng `data[]` từ body `{data:[]}`. Rỗng khi body trả `[]`/thiếu —
  /// Json.objects bỏ phần tử lạ thay vì ném.
  List<Movie> fromDataArray(dynamic body) {
    final data = body is JsonMap ? body['data'] : body;
    return Json.objects(data).map(fromData).toList();
  }

  /// Tập metadata từ `/anime/{id}/episodes` — MỘT tập/season. interface yêu cầu
  /// mùa số, Kitsu đếm number tuyệt đối nên quy season=1, index=number.
  @override
  Episode episode(JsonMap json) {
    final attrs = json['attributes'] is JsonMap
        ? (json['attributes'] as JsonMap)
        : const <String, dynamic>{};
    return Episode(
      movieId: '',
      season: 1,
      index: Json.integer(attrs['number']),
      name: Json.text(attrs['canonicalTitle']),
      id: Json.text(json['id']),
    );
  }

  /// Kitsu không có endpoint liệt kê thể loại/quốc gia — version trả rỗng.
  @override
  Category category(JsonMap json) => Category(id: '', name: '', slug: '');

  /// `titles.en` (tên Anh) là originTitle; thiếu thì canonialTitle giữ vai trò.
  static String _originTitle(JsonMap a) {
    final titles = a['titles'] is JsonMap
        ? (a['titles'] as JsonMap)
        : const <String, dynamic>{};
    final en = Json.text(titles['en']);
    return en.isNotEmpty ? en : _title(a);
  }

  /// Tiêu đề hiển thị: canonicalTitle là chuẩn (đã probe là tên ổn định quốc tế).
  static String _title(JsonMap a) => Json.text(a['canonicalTitle']);

  /// Lấy ảnh từ map cỡ ảnh `{tiny,small,medium,large,original}` — medium là đủ
  /// cho poster, nhưng fallback dần các cỡ nếu thiếu (phim trẻ có thể chỉ có
  /// tiny). `or` cho phép rơi về ảnh khác (poster làm nền khi thiếu cover).
  static String _image(dynamic raw, {String or = ''}) {
    if (raw is! JsonMap) return or;
    for (final k in const ['medium', 'large', 'original', 'small', 'tiny']) {
      final v = Json.text(raw[k]);
      if (v.isNotEmpty) return v;
    }
    return or;
  }

  /// startDate "2006-10-04" -> năm 2006; thiếu/rỗng -> 0 (UI ẩn).
  static int _year(dynamic raw) {
    final s = Json.text(raw);
    if (s.length >= 4) {
      final y = int.tryParse(s.substring(0, 4));
      if (y != null) return y;
    }
    return 0;
  }

  /// Rating Kitsu thang 100 ("83.07") -> nhãn "★ 8.3" cho khớp nguồn thang 10.
  static String _rating(dynamic raw) {
    final s = Json.text(raw);
    if (s.isEmpty) return '';
    final v = double.tryParse(s);
    if (v == null || v <= 0) return '';
    return '★ ${(v / 10).toStringAsFixed(1)}';
  }
}
