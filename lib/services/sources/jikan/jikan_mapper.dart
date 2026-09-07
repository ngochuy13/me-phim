import '../../../models/category.dart';
import '../../../models/episode.dart';
import '../../../models/movie.dart';
import '../../json.dart';
import '../../source/source_mapper.dart';

/// Dịch JSON Jikan (proxy MyAnimeList) sang model dùng chung.
///
/// Hình dạng là kiểu cổ điển `{pagination, data}` (khác JSON:API Kitsu):
/// - Mỗi phim `data[i]`: `mal_id` (số, khoá bền), `title` chuẩn + `title_english`
///   làm originTitle, `images.jpg.image_url/large_image_url` là **chuỗi url trong
///   map lồng** (không phải map cỡ như Kitsu/AniList).
/// - `score` thang **0-10** (float, vd 8.75) — đúng thang app dùng, giữ nguyên
///   thành nhãn "★ 8.8" (khác kitsu/anilist phải chia 10).
/// - `type` ('TV'/'Movie'/'OVA'...) quy lẻ/bộ; `episodes` là SỐ tập metadata
///   (không phải danh sách) — đủ cho nhãn "Tập x/x".
/// - `genres[]` có name — lấp được tag thể loại lên thẻ/chi tiết.
class JikanMapper extends SourceMapper {
  const JikanMapper();

  /// Bóc một phim từ `data[i]`. Chi tiết và danh sách/tìm chung shape này (chỉ
  /// khác chỗ bọc) nên dùng chung một hàm.
  static Movie _fromData(JsonMap m) {
    final id = Json.integer(m['mal_id']);
    final images = m['images'] is JsonMap ? (m['images'] as JsonMap) : const {};
    final jpg = images['jpg'] is JsonMap
        ? (images['jpg'] as JsonMap)
        : const {};
    final title = Json.text(m['title']);
    final english = Json.text(m['title_english']);
    final poster = Json.text(
      jpg['large_image_url'],
      or: Json.text(jpg['image_url']),
    );
    return Movie(
      // mal_id là số (0 nếu thiếu) -> rỗng như `unknown`, tránh id '0' gây trùng.
      id: id == 0 ? '' : id.toString(),
      slug: id == 0 ? '' : id.toString(),
      title: title,
      originTitle: (english.isNotEmpty && english != title) ? english : '',
      poster: poster,
      // Jikan không có ảnh nền ngang — dùng poster làm nền header (như omdb).
      backdrop: poster,
      year: Json.integer(m['year'], or: _airedYear(m)),
      // type 'Movie' -> phim lẻ (1); TV/OVA/ONA/SPECIAL -> phim bộ (2).
      type: Json.text(m['type']).toLowerCase() == 'movie' ? 1 : 2,
      // `episodes` là SỐ tập metadata -> nhãn "Tập x/x"; không phải danh sách.
      episodeTotal: Json.integer(m['episodes']),
      genres: _genres(m['genres']),
      description: Json.text(m['synopsis']),
      // score thang 0-10 giữ nguyên -> "★ 8.8" khớp các nguồn thang 10.
      status: _score(m['score']),
    );
  }

  /// Danh sách / kết quả tìm: bọc trong `{pagination, data:[...]}`.
  List<Movie> fromDataArray(dynamic body) {
    final data = body is JsonMap ? body['data'] : body;
    return Json.objects(data).map(_fromData).toList();
  }

  /// Hợp đồng `SourceMapper.movie` bắt buộc — chi tiết theo id bọc `{data:{}}`
  /// object đơn; thiếu/null -> `Movie.unknown` để trang giữ bản đã có, không ném.
  @override
  Movie movie(JsonMap json) {
    final JsonMap inner = json['data'] is JsonMap
        ? (json['data'] as JsonMap)
        : const {};
    return _fromData(inner);
  }

  /// Tập metadata từ `/anime/{id}/episodes` — mỗi mục có `mal_id` + `title`.
  @override
  Episode episode(JsonMap json) {
    return Episode(
      movieId: '',
      season: 1,
      index: Json.integer(json['mal_id']),
      name: Json.text(json['title']),
      id: Json.integer(json['mal_id']).toString(),
    );
  }

  /// Không có endpoint liệt kê thể loại/quốc gia (genre là field theo từng phim,
  /// không phải danh mục) — danh mục rỗng cho hợp đồng interface.
  @override
  Category category(JsonMap json) => Category(id: '', name: '', slug: '');

  /// `genres[]` là mảng `{mal_id,name}` — lấy tên lấp thẻ thể loại.
  static List<String> _genres(dynamic raw) => Json.objects(
    raw,
  ).map((g) => Json.text(g['name'])).where((n) => n.isNotEmpty).toList();

  /// `score` thang 0-10 (float). Làm tròn 1 chữ số, vd 8.75 -> "★ 8.8".
  static String _score(dynamic raw) {
    final v = Json.decimal(raw);
    if (v <= 0) return '';
    return '★ ${v.toStringAsFixed(1)}';
  }

  /// `year` field lúc có, lúc thiếu (phim mới có thể null) — rơi về năm từ
  /// `aired.from` nếu có, để thẻ vẫn hiện năm.
  static int _airedYear(JsonMap m) {
    final aired = m['aired'] is JsonMap ? (m['aired'] as JsonMap) : const {};
    final from = Json.text(aired['from']);
    if (from.length >= 4) {
      final y = int.tryParse(from.substring(0, 4));
      if (y != null) return y;
    }
    return 0;
  }
}
