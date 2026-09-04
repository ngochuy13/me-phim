import '../../../models/category.dart';
import '../../../models/episode.dart';
import '../../../models/movie.dart';
import '../../json.dart';
import '../../source/source_mapper.dart';

/// Dịch JSON thô của Episodate sang model dùng chung.
///
/// Envelope giống chuẩn omdb (phẳng, không bọc `data.*`): danh sách
/// `tv_shows[]`, chi tiết `tvShow`. Khác omdb ở chỗ Episodate **chỉ** có phim
/// bộ/TV — mỗi `tvShow` đều là series có mùa. Trường ảnh là `image_thumbnail_path`
/// (danh sách) / `image_path` (chi tiết), khác tên `Poster` của omdb.
class EpisodateMapper extends SourceMapper {
  const EpisodateMapper();

  /// Movie từ mục danh sách (`most-popular`/`search` — chung shape `tv_shows[]`,
  /// chỉ có thumbnail, không có mô tả/tập).
  Movie fromList(JsonMap json) => Movie(
    // Permalink là slug thuần (không tiền tố id) — là khoá ổn định duy nhất để
    // mở chi tiết qua `show-details?q=`, nên dùng làm cả id lẫn slug. id số của
    // Episodate cũng bền nhưng mapper chi tiết chỉ trả permalink nên phải dùng
    // slug để hai chiều khớp nhau (đã probe: chi tiết không có trường id số).
    id: Json.text(json['permalink']),
    slug: Json.text(json['permalink']),
    title: Json.text(json['name']),
    poster: Json.text(json['image_thumbnail_path']),
    // year rút từ `start_date` ("2008-01-20" -> 2008); thiếu -> 0 rồi UI ẩn.
    year: _yearFromDate(json['start_date']),
    // Episodate chỉ có phim bộ/TV nên luôn type 2 (bộ) — có mùa/tập.
    type: 2,
  );

  /// Movie từ chi tiết (`show-details`) — đủ metadata: mô tả, thể loại, quốc gia,
  /// điểm, network, tổng tập.
  @override
  Movie movie(JsonMap json) {
    final poster = Json.text(json['image_path']);
    final thumb = Json.text(json['image_thumbnail_path']);
    // Chi tiết không có `image_path` (phim thiếu ảnh full) thì về thumbnail;
    // ngược lại nếu thiếu thumb thì dùng image_path.
    final image = poster.isNotEmpty ? poster : thumb;
    final type = 2;
    return Movie(
      id: Json.text(json['permalink']),
      slug: Json.text(json['permalink']),
      title: Json.text(json['name']),
      originTitle: Json.text(json['name']),
      poster: image,
      // Chỉ có một ảnh duy nhất — dùng cho cả nền header (như omdb).
      backdrop: image,
      year: _yearFromDate(json['start_date']),
      type: type,
      countries: _one(Json.text(json['country'])),
      genres: _genres(json['genres']),
      // `description` là HTML `<b>…</b>` — bỏ thẻ cho sạch khi hiển thị.
      description: _stripHtml(Json.text(json['description'])),
      // Điểm `9.4194` -> nhãn "★ 9.4"; rỗng nếu không có.
      status: _rating(json['rating']),
      // Episodate expose `episodes[]` (metadata tập) — đếm được tổng tập.
      episodeTotal: Json.objects(json['episodes']).length,
    );
  }

  /// Episodate có `episodes[]` (mùa/tập/tên/ngày phát) ở chi tiết — đây là
  /// metadata danh sách tập, **không phải** link phát. Interface `fetchEpisodes`
  /// bắt buộc nên mapper dịch được, nhưng backend trả rỗng (đúng quy ước omdb)
  /// vì cờ `streams:false` nghĩa là UI không bao giờ hiện danh sách tập — dựng
  /// ảo các tập vô dụng để UI lại hiện nút phát chết là sai.
  @override
  Episode episode(JsonMap json) =>
      Episode(movieId: '', season: 1, index: 1, name: '');

  @override
  Category category(JsonMap json) => Category(id: '', name: '', slug: '');

  static int _yearFromDate(dynamic raw) {
    final s = Json.text(raw);
    // start_date có dạng chuỗi ISO "2008-01-20" — lấy 4 số đầu.
    if (s.length >= 4) {
      final y = int.tryParse(s.substring(0, 4));
      if (y != null) return y;
    }
    return 0;
  }

  /// country là chuỗi mã 2 ký tự ("US") — giữ nguyên như nhãn thô (không đổi
  /// sang tên đầy đủ: Episodate không cung cấp bảng mã nên "US" là trung thực).
  static List<String> _one(String raw) => raw.isEmpty ? const [] : [raw];

  /// genres[] là mảng chuỗi — lọc bỏ chuỗi rỗng.
  static List<String> _genres(dynamic raw) => (raw is List ? raw : const [])
      .map(Json.text)
      .where((s) => s.isNotEmpty)
      .toList();

  /// rating như "9.4194" -> nhãn "★ 9.4" (1 chữ số thập phân).
  static String _rating(dynamic raw) {
    final s = Json.text(raw);
    if (s.isEmpty) return '';
    final v = double.tryParse(s);
    if (v == null || v <= 0) return '';
    return '★ ${v.toStringAsFixed(1)}';
  }

  /// Bỏ thẻ HTML đơn giản (mô tả Episodate chỉ có `<b>`/`<i>`).
  static String _stripHtml(String html) => html
      .replaceAll(RegExp(r'<[^>]+>'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}
