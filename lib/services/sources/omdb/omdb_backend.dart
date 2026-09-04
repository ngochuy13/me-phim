import 'package:http/http.dart' as http;

import '../../../models/category.dart';
import '../../../models/episode.dart';
import '../../../models/movie.dart';
import '../../api_types.dart';
import '../../json.dart';
import '../../movie_backend.dart';
import '../../source/movie_source.dart';
import '../../source/source_capabilities.dart';
import '../../source/source_http.dart';
import 'omdb_mapper.dart';
import 'omdb_site.dart';

/// Nguồn `OMDb` — **metadata thuần** (tra thông tin phim theo IMDb), không có
/// link phát. Phục vụ "tra cứu": đủ Title/Plot/Genre/Poster/imdbRating để lấp
/// thông tin phim nước ngoài mà nguồn Việt (mamphim/ophim) hay thiếu.
///
/// Vì không phát được nên khai `streams:false` — UI ẩn hẳn play bar + danh sách
/// tập, chỉ hiện thông tin. resolveStream/fetchEpisodes vẫn hiện thực (interface
/// bắt buộc) nhưng trả rỗng, không bao giờ bị UI gọi.
const MovieSource kOmdbSource = MovieSource(
  id: 'omdb',
  label: 'OMDb',
  host: 'www.omdbapi.com',
  description: 'Metadata IMDb: thông tin phim nước ngoài (tra cứu)',
  capabilities: SourceCapabilities(
    // Không phát được -> tắt hết stream/tập.
    streams: false,
    search: true,
    hasSeries: false, // Metadata không phân biệt ra danh sách phim bộ.
    categoryFilter: false, // Không có danh mục thể loại để liệt kê.
    countryFilter: false,
    // Lọc năm theo query `y=` chạy được (đã probe: `s=inception&y=2010` ra đúng
    // phim 2010) nên để bật — nhưng chỉ có nghĩa đi kèm từ khoá tìm.
    yearFilter: true,
    typeFilter: false, // Không có loại phim lẻ/bộ độc lập để lọc.
    // Không phát được nên "mới cập nhật"/"xem nhiều" vô nghĩa — 1 mục là UI ẩn
    // menu sắp xếp (đúng chuẩn repo: `sorts.length > 1` mới hiện).
    sorts: [SortOption.latest],
    dubVi: false,
    subtitleVi: false,
  ),
  build: OmdbBackend.new,
);

/// Danh sách phim dùng làm feed "Phim mới". `fetchMovies` interface không có
/// "từ khoá mặc định", nên dùng một từ khoá **rộng** + `type=movie` để ra ổn
/// định nhiều kết quả phim lẻ (đã probe). Đây không phải phim "mới" thật sự —
/// chỉ là một danh sách khám phá ổn định từ OMDb.
const String kOmdbDefaultFeedQuery = 'love';

/// Client `www.omdbapi.com` — JSON phẳng, `Response: "True"/"False"` (không
/// HTTP lỗi). Mọi tham số đổ vào query; path luôn rỗng.
class OmdbBackend extends MovieBackend with SourceHttp {
  OmdbBackend({http.Client? client}) : httpClient = client ?? http.Client();

  @override
  final http.Client httpClient;
  @override
  List<String> get baseUrls => const [kOmdbBaseUrl];
  @override
  String get logName => 'OMDb';

  final OmdbMapper _map = const OmdbMapper();

  @override
  Map<String, String> headers({required bool auth, required bool json}) =>
      // OMDb có rate limit (1000 req/ngày); gửi accept JSON cho gọn body.
      const {'accept': 'application/json'};

  @override
  Future<dynamic> unwrap(http.Response res) async {
    // OMDb lúc nào cũng trả 200 kể cả lỗi nghiệp vụ (`Response: False`), nên
    // lỗi ra hiện trong body chứ không phải HTTP status như ophim.
    final body = await decodeBody(res);
    if (body is Map && body['Response'] == 'False') {
      final err = Json.text(body['Error']);
      // "Movie not found!" của search = hết kết quả (không phải lỗi) — trả `{}`
      // để `_searchResults` cho danh sách rỗng, đúng chuẩn element rỗng của repo.
      if (err == 'Movie not found!' || err == 'Incorrect IMDb ID.') {
        return const <String, dynamic>{};
      }
      throw ApiException(err.isEmpty ? 'Không tìm thấy phim.' : err);
    }
    return body;
  }

  Map<String, dynamic> _query(Map<String, dynamic> extra) => {
    'apikey': kOmdbApiKey,
    ...extra,
  };

  /// `fetchMovies` / `searchMovies` đều đi qua tìm kiếm `?s=` — khác endpoint
  /// nhau (danh sách vs tìm) nhưng OMDb không có đường "danh sách phim mới".
  /// Trả về nguyên object để mapper tự lấy `Search[]`.
  Future<dynamic> _search(String q, {int page = 1}) async {
    if (q.isEmpty) return const {};
    return get('', _query({'s': q, 'page': page}));
  }

  @override
  Future<List<Movie>> fetchMovies({
    required MovieFilter filter,
    int page = 1,
  }) async {
    // `fetchMovies` interface không truyền từ khoá -> dùng từ khoá feed mặc định.
    final data = await _search(kOmdbDefaultFeedQuery, page: page);
    return _searchResults(data);
  }

  @override
  Future<List<Movie>> searchMovies(String keyword, {int page = 1}) async {
    final data = await _search(keyword, page: page);
    return _searchResults(data);
  }

  List<Movie> _searchResults(dynamic data) {
    // Tìm thấy -> `data.Search[]` (phim lẻ/bộ trả 'movie'/'series'); rỗng nếu
    // không có — parse không ném lỗi cho body lạ.
    final items = data is JsonMap ? data['Search'] : null;
    return items is List
        ? Json.objects(items).map(_map.fromSearch).toList()
        : const [];
  }

  @override
  Future<Movie> fetchMovieDetail(String id) async {
    final data = await get('', _query({'i': id}));
    return OmdbMapper().movie(data is JsonMap ? data : const {});
  }

  // ----------------------------------------------------------- Stream / tập
  // Metadata-only: không có link phát, không có danh sách tập. Interface bắt
  // buộc nên phải hiện thực — trả rỗng/mình-nó để khi nào vô tình bị gọi cũng
  // không nổ; cờ `streams:false` đảm bảo UI không bao giờ gọi tới.
  @override
  Future<List<Episode>> fetchEpisodes(String movieId) async => const [];

  @override
  Future<Episode> resolveStream(Episode episode) async => episode;

  // ------------------------------------------------- Thể loại / quốc gia
  // OMDb không có endpoint liệt kê thể loại/quốc gia — trả rỗng; cờ filter
  // `false` nên Home không đụng tới.
  @override
  Future<List<Category>> fetchCategories() async => const [];

  @override
  Future<List<Category>> fetchCountries() async => const [];

  @override
  void dispose() {
    httpClient.close();
  }
}
