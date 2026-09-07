import '../../../models/category.dart';
import '../../../models/episode.dart';
import '../../../models/movie.dart';
import '../../json.dart';
import '../../source/source_mapper.dart';

extension on JsonMap {
  /// Đọc một trường con dạng object `{}` an toàn — `map[k]` lúc null/nhầm kiểu
  /// thì về map rỗng chứ không ném (AniList trả phim thiếu field này nọ).
  JsonMap obj(Object k) =>
      (this[k] is JsonMap ? this[k] as JsonMap : const <String, dynamic>{});
}

/// Dịch GraphQL JSON của AniList (anime) sang model dùng chung.
///
/// Hình dạng khác hẳn omdb/episodate/cinemeta/kitsu:
/// - Mỗi anime là `Media` với `id` **số**, `title{romaji,english}` (romaji là tên
///   chuẩn hiển thị, english là tên Anh), `coverImage{large,extraLarge,color}` là
///   **map cỡ ảnh** (không phải chuỗi url đơn — giống kitsu).
/// - `averageScore` thang **0-100** (AniList) — quy về 10 để nhãn "★ 8.0" khớp
///   các nguồn thang 10 (omdb/episodate).
/// - `format` (TV/OVA/ONA/SPECIAL = phim bộ "series"; MOVIE = phim lẻ) dùng để quy
///   `type` 1/2; `episodes` là **metadata số tập** (không phải danh sách).
/// - `startDate.year` là năm phát hành.
/// - `description(asHtml:false)` an toàn có thể chứa tag HTML (vd `<i>`) — lọc sạch
///   trước khi hiển thị thay vì đổ chuỗi tag vào màn chi tiết.
class AnilistMapper extends SourceMapper {
  const AnilistMapper();

  /// Bóc một anime từ `data.Page.media[]` hoặc `data.Media` — hai chỗ cùng shape.
  static Movie _fromMedia(JsonMap m) {
    final id = Json.integer(m['id']).toString();
    final title = m.obj('title');
    final cover = m.obj('coverImage');
    final romaji = Json.text(title['romaji']);
    final english = Json.text(title['english']);
    // Poster ưu tiên extraLarge (ảnh to) rồi large; background dùng banner ngang,
    // thiếu thì về poster để header không trống (giống omdb dùng poster làm nền).
    final poster = _image(cover);
    return Movie(
      id: id == '0'
          ? ''
          : id, // id bắt buộc khoá bền — không có thì rỗng như `unknown`.
      // romaji là tên chuẩn; english chỉ giữ vai originTitle nếu khác romaji.
      title: romaji.isNotEmpty ? romaji : english,
      originTitle: (english.isNotEmpty && english != romaji) ? english : '',
      slug: id,
      poster: poster,
      backdrop: Json.text(m['bannerImage'], or: poster),
      year: Json.integer(m.obj('startDate')['year']),
      // format == MOVIE -> phim lẻ (1); TV/OVA/ONA/SPECIAL/TV_SHORT -> phim bộ (2).
      type: Json.text(m['format']).toUpperCase() == 'MOVIE' ? 1 : 2,
      // AniList đếm total episodes theo id phim — đủ cho nhãn "Tập x/x" trên thẻ.
      episodeTotal: Json.integer(m['episodes']),
      genres: const [],
      description: _clean(Json.text(m['description'])),
      // averageScore ASSUMES thang 0-100 -> "★ 8.0"; score rỗng -> không nhãn.
      status: _rating(m['averageScore']),
    );
  }

  /// Danh sách / kết quả tìm: AniList bọc trong `data.Page.media[]`.
  List<Movie> fromPage(dynamic body) {
    final page = body is JsonMap ? body.obj('data').obj('Page') : const {};
    return Json.objects(page['media']).map(_fromMedia).toList();
  }

  /// Hợp đồng `SourceMapper.movie` bắt buộc — chi tiết theo id bọc `data.Media`
  /// object đơn; thiếu/null (phim không còn tồn tại) -> `Movie.unknown` để trang
  /// chi tiết giữ bản đã có, không ném.
  @override
  Movie movie(JsonMap json) {
    final media = json.obj('data')['Media'];
    return media is JsonMap ? _fromMedia(media) : Movie.unknown;
  }

  /// Không có danh sách tập thật (cơ sở `Media` chỉ có `episodes` là số) — không
  /// dùng; trả tập mặc định rỗng cho hợp đồng interface.
  @override
  Episode episode(JsonMap json) =>
      const Episode(movieId: '', season: 1, index: 0, name: '');

  /// Không có endpoint liệt kê thể loại/quốc gia (genre là field theo từng phim,
  /// không phải danh mục) — trả danh mục rỗng cho hợp đồng interface.
  @override
  Category category(JsonMap json) => Category(id: '', name: '', slug: '');

  /// Ảnh từ map cỡ `{large, extraLarge, color}` — extraLarge to hơn nên ưu tiên,
  /// fallback large nếu thiếu (phim trẻ có thể chỉ có large).
  static String _image(JsonMap cover) {
    for (final k in const ['extraLarge', 'large']) {
      final v = Json.text(cover[k]);
      if (v.isNotEmpty) return v;
    }
    return '';
  }

  /// Rating AniList thang 0-100 (int) -> thang 10 thành nhãn "★ 8.0".
  static String _rating(dynamic raw) {
    final v = Json.integer(raw);
    if (v <= 0) return '';
    return '★ ${(v / 10).toStringAsFixed(1)}';
  }

  /// AniList vẫn để tag HTML sót lại (vd `<i>`, `<br>`) dù `asHtml:false` — gỡ
  /// tag để description hiển thị sạch trên màn chi tiết.
  static String _clean(String s) => s
      .replaceAll(RegExp(r'<[^>]*>'), '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}
