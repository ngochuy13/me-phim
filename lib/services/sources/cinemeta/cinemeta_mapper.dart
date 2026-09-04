import '../../../models/category.dart';
import '../../../models/episode.dart';
import '../../../models/movie.dart';
import '../../json.dart';
import '../../source/source_mapper.dart';

/// Dịch JSON thô của Cinemeta sang model dùng chung.
///
/// Envelope kiểu Stremio: danh sách bọc `{metas:[]}`, chi tiết bọc `{meta:{}}`.
/// Mỗi meta là object phẳng, id IMDb `tt...`. Search movie trả meta rất mỏng
/// (chỉ id/type/name/poster/background) nhưng catalog và detail đủ trường — nên
/// mapper phải chịu được "thiếu trường" (dùng [Json] -> rỗng), không ném.
class CinemetaMapper extends SourceMapper {
  const CinemetaMapper();

  /// `type` của Cinemeta: 'movie'/'series'. App dùng 1 = lẻ, 2 = bộ — movie -> 1,
  /// còn lại (series, hoặc thiếu) -> 2.
  static int _typeToInt(dynamic raw) =>
      raw?.toString().toLowerCase() == 'movie' ? 1 : 2;

  /// Movie từ MỘT meta bất kỳ (danh sách / tìm / chi tiết — chung shape gốc).
  /// [indexOf]/[nameOf] cho phép seek khác list.
  static Movie _fromMeta(
    JsonMap json, {
    String Function(JsonMap)? indexOf,
    String Function(JsonMap)? nameOf,
  }) {
    final id = indexOf != null ? indexOf(json) : Json.text(json['id']);
    return Movie(
      id: id,
      slug: id, // Không có slug ổn định riêng — dùng luôn id IMDb.
      title: nameOf != null ? nameOf(json) : Json.text(json['name']),
      poster: Json.text(json['poster']),
      // Chỉ một/thường có hai loại ảnh — chi tiết thiếu `background` thì dùng
      // poster cho nền header (như omdb): đỡ header trống.
      backdrop: Json.text(json['background'], or: Json.text(json['poster'])),
      year: _year(json['year']),
      type: _typeToInt(json['type']),
      genres: _list(json['genres'], json['genre']),
      countries: _one(json['country']),
      description: Json.text(json['description']),
      // imdbRating kiểu "8.8" -> nhãn điểm "★ 8.8"; rỗng khi thiếu/"".
      status: _rating(Json.text(json['imdbRating'])),
      // Meta series expose `videos[]` (metadata từng tập) — đếm được tổng tập
      // (danh sách/tìm movie thiếu trường này -> 0, UI chỉ hiện tổng khi phim bộ).
      episodeTotal: Json.objects(json['videos']).length,
    );
  }

  /// Seeker từ một meta bất kỳ (danh sách / tìm / chi tiết). Mục có thể thiếu
  /// `id` nhưng luôn có `imdb_id` — id IMDb là khoá bền duy nhất để mở chi tiết.
  Movie fromMeta(JsonMap json) => _fromMeta(
    json,
    indexOf: (m) => Json.text(m['id'], or: Json.text(m['imdb_id'])),
    nameOf: (m) => Json.text(m['name']),
  );

  /// Hợp đồng `SourceMapper.movie` bắt buộc — cùng shape với [fromMeta].
  @override
  Movie movie(JsonMap json) => fromMeta(json);

  /// Bóc `metas[]` từ body `{metas:[]}` — rỗng khi trả `{}` (search hết kết quả/
  /// type sai). Json.objects bỏ qua phần tử lạ thay vì ném.
  List<Movie> metas(dynamic data) {
    if (data is! JsonMap) return const [];
    return Json.list(data['metas'], fromMeta);
  }

  /// Year "2010" / "2008–2013" -> năm đầu; rỗng -> 0 (UI ẩn).
  static int _year(dynamic raw) =>
      int.tryParse(Json.text(raw).split('–').first.split('-').first.trim()) ??
      0;

  /// `genres` (chi tiết) / `genre` (danh sách) là mảng chuỗi — gom 2 tên trường
  /// vì Cinemeta đặt khác nhau theo từng endpoint.
  static List<String> _list(dynamic a, dynamic b) => [
    ...(a is List ? a : const []),
    ...(b is List ? b : const []),
  ].map(Json.text).where((s) => s.isNotEmpty).toSet().toList();

  /// `country` là chuỗi "United States, Mexico" — cắt theo phẩy (như omdb).
  static List<String> _one(dynamic raw) => Json.text(
    raw,
  ).split(',').map((s) => s.trim()).where((s) => s.isNotEmpty).toList();

  static String _rating(String s) {
    if (s.isEmpty) return '';
    final v = double.tryParse(s);
    if (v == null || v <= 0) return '';
    return '★ $s';
  }

  // ---- Interface bắt buộc: Cinemeta không phát được / không liệt kê được ----
  // Dù meta series có `videos[]` (metadata tập) nhưng đó KHÔNG phải link phát và
  // cờ `streams:false` nghĩa là UI không bao giờ hiện danh sách tập — dựng ảo
  // các tập để UI hiện nút phát chết là sai nên trả rỗng (đúng quy ước omdb).
  @override
  Episode episode(JsonMap json) =>
      Episode(movieId: '', season: 1, index: 1, name: '');

  @override
  Category category(JsonMap json) => Category(id: '', name: '', slug: '');
}
