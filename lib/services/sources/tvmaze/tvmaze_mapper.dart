import '../../../models/category.dart';
import '../../../models/episode.dart';
import '../../../models/movie.dart';
import '../../json.dart';
import '../../source/source_mapper.dart';

/// Dịch JSON thô của TVmaze sang model dùng chung.
///
/// Mỗi `show` là object phẳng: id số, `image` là map `{medium, original}`
/// (không phải chuỗi url đơn như omdb), `summary` là HTML, `rating.average` là
/// điểm, `network`/`webChannel` lồng nhau. Ba envelope khác nhau:
/// - Feed `/shows?page=` -> mảng show thẳng.
/// - Search `/search/shows` -> `[{score, show:{...}}]` — show **lồng dưới `show`**.
/// - Detail `/shows/{id}` -> show đơn.
///
/// Mapper phải chịu được "thiếu trường" (dùng [Json] -> rỗng), không ném.
class TvmazeMapper extends SourceMapper {
  const TvmazeMapper();

  /// Movie từ MỘT show (feed/detail). [indexOf] cho phép seek khác list.
  static Movie _fromShow(JsonMap json) {
    final id = Json.text(json['id']);
    final poster = _image(json['image']);
    // network (truyền hình truyền thống) hay webChannel (phát web) — network ưu
    // tiên, thiếu mới nhảy sang webChannel (một show có một trong hai). Cả hai
    // là object `{name, ...}` — lấy `name` ("CBS") làm nhãn quốc gia.
    final network = _networkName(json['network']);
    final channel = _networkName(json['webChannel']);
    return Movie(
      // id số TVmaze là khoá bền duy nhất để mở chi tiết theo từng nguồn.
      id: id,
      slug: id,
      title: Json.text(json['name']),
      originTitle: Json.text(json['name']),
      poster: poster,
      // Chỉ có ảnh portrait — dùng cho cả nền header (như omdb).
      backdrop: poster,
      // `premiered` "2013-06-24" -> năm 2013; thiếu -> 0 (UI ẩn).
      year: _year(json['premiered']),
      // TVmaze chỉ có phim bộ/TV -> luôn type 2 (có mùa/tập thật).
      type: 2,
      genres: _genres(json['genres']),
      // Summary là HTML -> bỏ thẻ cho sạch khi hiển thị.
      description: _stripHtml(Json.text(json['summary'])),
      // rating.average "6.6" -> nhãn "★ 6.6"; rỗng khi thiếu/<=0.
      status: _rating(json['rating']),
      // network name (vd "CBS") là "quốc gia" gần nhất TVmaze có — hiện như thẻ.
      countries: network.isNotEmpty
          ? [network]
          : (channel.isNotEmpty ? [channel] : const []),
    );
  }

  /// Một show từ feed/chi tiết (show vốn là object phẳng).
  Movie fromShow(JsonMap json) => _fromShow(json);

  /// Hợp đồng `SourceMapper.movie` bắt buộc — show đơn.
  @override
  Movie movie(JsonMap json) => _fromShow(json);

  /// Bóc mảng show thành danh sách Movie — feed `/shows?page=` (mảng thẳng).
  List<Movie> shows(dynamic data) => Json.objects(data).map(fromShow).toList();

  /// Bóc kết quả search `[{score, show:{...}}]` — bỏ `score`, lấy `show` lồng.
  List<Movie> search(dynamic data) =>
      Json.objects(_unwrapSearch(data)).map((e) => _fromShow(e)).toList();

  /// Với body search, `show` nằm dưới `show` của từng phần tử `{score, show}` —
  /// bóc từng phần để mảng kết quả chỉ còn object show phẳng.
  static List<dynamic> _unwrapSearch(dynamic data) {
    if (data is! List) return const [];
    return [
      for (final e in data)
        if (e is JsonMap && e['show'] is JsonMap) e['show'],
    ];
  }

  /// Tập metadata từ `/shows/{id}/episodes` — MỘT tập/mùa. id episode dùng làm
  /// id tập; season/number là số thật của nguồn.
  @override
  Episode episode(JsonMap json) => Episode(
    id: Json.text(json['id']),
    movieId: '',
    season: Json.integer(json['season'], or: 1),
    index: Json.integer(json['number'], or: 1),
    name: Json.text(json['name']),
  );

  /// TVmaze không có endpoint liệt kê thể loại/quốc gia — version rỗng.
  @override
  Category category(JsonMap json) => Category(id: '', name: '', slug: '');

  /// Bóc `name` từ object `{id, name, ...}` của network/webChannel; lạ -> rỗng.
  static String _networkName(dynamic raw) =>
      raw is JsonMap ? Json.text(raw['name']) : '';

  /// Lấy ảnh từ map `{medium, original}` — ưu tiên `medium` (đủ cho poster,
  /// nhẹ hơn original); thiếu mới rơi về original. Không phải chuỗi url đơn.
  static String _image(dynamic raw) {
    if (raw is! JsonMap) return '';
    final medium = Json.text(raw['medium']);
    if (medium.isNotEmpty) return medium;
    return Json.text(raw['original']);
  }

  /// `premiered` "2013-06-24" -> năm 2013; thiếu/rỗng -> 0 (UI ẩn).
  static int _year(dynamic raw) {
    final s = Json.text(raw);
    if (s.length >= 4) {
      final y = int.tryParse(s.substring(0, 4));
      if (y != null) return y;
    }
    return 0;
  }

  /// rating.average là `{average: 6.6}` -> nhãn "★ 6.6"; thiếu/<=0 -> rỗng.
  static String _rating(dynamic raw) {
    final s = Json.text(raw is JsonMap ? raw['average'] : null);
    if (s.isEmpty) return '';
    final v = double.tryParse(s);
    if (v == null || v <= 0) return '';
    return '★ ${v.toStringAsFixed(1)}';
  }

  /// genres[] là mảng chuỗi — lọc bỏ chuỗi rỗng.
  static List<String> _genres(dynamic raw) => (raw is List ? raw : const [])
      .map(Json.text)
      .where((s) => s.isNotEmpty)
      .toList();

  /// Bỏ thẻ HTML đơn giản (mô tả TVmaze chỉ có `<p>`/`<b>`/`<i>`).
  static String _stripHtml(String html) => html
      .replaceAll(RegExp(r'<[^>]+>'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}
