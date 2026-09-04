import '../../../models/category.dart';
import '../../../models/episode.dart';
import '../../../models/movie.dart';
import '../../json.dart';
import '../../source/source_mapper.dart';

/// Dịch JSON thô của OMDb sang model dùng chung.
///
/// Khác ophim/mamphim: OMDb không bọc envelope (`data.items`...), mỗi movie là
/// một object phẳng. Danh sách tìm kiếm chỉ có 5 trường (Title, Year, imdbID,
/// Type, Poster), chi tiết mới đủ trường — nên mapper phải chịu được "thiếu".
class OmdbMapper extends SourceMapper {
  const OmdbMapper();

  /// `Type` của OMDb: 'movie' / 'series' / 'episode'. App dùng số 2 = bộ,
  /// 1 = lẻ — movie -> 1, còn lại (series, hoặc không biết) -> 2.
  static int _typeToInt(dynamic raw) =>
      raw?.toString().toLowerCase() == 'movie' ? 1 : 2;

  /// IMDb id (`tt1375666`) làm khoá: ổn định, dùng để mở chi tiết qua `?i=` và
  /// làm khoá lưu tiến độ. `N/A` là OMDb viết cho mọi trường rỗng.
  static String _clean(dynamic v) {
    final s = Json.text(v);
    return s == 'N/A' ? '' : s;
  }

  /// Movie từ mục tìm kiếm (5 trường) — poster ảnh thật của IMDb (nếu có).
  Movie fromSearch(JsonMap json) => Movie(
    id: _clean(json['imdbID']),
    slug: _clean(json['imdbID']),
    title: _clean(json['Title']),
    year: Json.integer(json['Year']),
    poster: _clean(json['Poster']),
    // Search không trả explicit Type = phim lẻ/bộ; OMDb trả `_type`.
    type: _typeToInt(json['Type']),
  );

  /// Movie từ chi tiết (`?i=`/`?t=`) — đủ metadata: plot, genre, country, điểm.
  @override
  Movie movie(JsonMap json) {
    final poster = _clean(json['Poster']);
    final type = _typeToInt(json['Type']);
    // Phim lẻ không có khái niệm tập; series đếm được qua totalSeasons nhưng
    // không thể phát nên giữ 0 (chỉ là metadata).
    return Movie(
      id: _clean(json['imdbID']),
      slug: _clean(json['imdbID']),
      title: _clean(json['Title']),
      originTitle: _clean(json['Title']),
      poster: poster,
      backdrop:
          poster, // Chi tiết OMDb chỉ có một ảnh — dùng cho cả nền header.
      year: Json.integer(json['Year']),
      type: type,
      genres: _split(json['Genre']),
      countries: _split(json['Country']),
      description: _clean(json['Plot']),
      status: _rating(json['imdbRating']),
      // Phim lẻ thì "Phim lẻ"; series có tổng mùa.
      episodeTotal: type == 2 ? Json.integer(json['totalSeasons'], or: 0) : 0,
    );
  }

  /// OMDb không có épisodes/stream — interface bắt buộc; trả về rỗng. UI không
  /// bao giờ gọi (cờ `streams:false`), chỉ để hợp đồng không nổ.
  @override
  Episode episode(JsonMap json) =>
      Episode(movieId: _clean(json['imdbID']), season: 1, index: 1, name: '');

  /// OMDb không có danh mục thể loại/quốc gia để liệt kê — trả rỗng (cờ filter
  /// là `false` nên UI không dùng).
  @override
  Category category(JsonMap json) => Category(id: '', name: '', slug: '');

  /// Genre/Country là chuỗi "A, B, C" (không phải mảng) — cắt theo dấu phẩy.
  static List<String> _split(dynamic raw) => _clean(
    raw,
  ).split(',').map((s) => s.trim()).where((s) => s.isNotEmpty).toList();

  /// imdbRating kiểu "8.8" -> nhãn điểm ("★ 8.8") hoặc rỗng khi `N/A`.
  static String _rating(dynamic raw) {
    final s = _clean(raw);
    return s.isEmpty ? '' : '★ $s';
  }
}
