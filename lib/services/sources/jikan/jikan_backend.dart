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
import 'jikan_mapper.dart';
import 'jikan_site.dart';

/// Nguồn `Jikan` — proxy **metadata anime của MyAnimeList** (JSON, không key,
/// ~3 req/s). Không có link phát; chỉ lấp thông tin anime (tên/ảnh/mô tả/điểm/
/// thể loại/số tập) như Kitsu/AniList.
///
/// Jikan thỉnh thoảng trả 504 khi MAL upstream nghẽn ("failed to connect to
/// MyAnimeList") — đây là lỗi phía Jikan, không phải app; unwrap bóc 504 thành
/// [ApiException] rõ ràng để UI báo nguồn đang lỗi thay vì nuốt thành list rỗng
/// (điểm khác Kitsu: Kitsu 429, Jikan 504).
const MovieSource kJikanSource = MovieSource(
  id: 'jikan',
  label: 'Jikan',
  host: 'api.jikan.moe',
  description: 'Metadata anime (Không phát được)',
  capabilities: SourceCapabilities(
    // Không có link phát -> tắt stream -> UI ẩn play bar "Xem ngay".
    streams: false,
    search: true, // `?q=` tìm anime chạy được (tham số chính thức, đã probe).
    // Probe `/anime/{id}/episodes` nhiều lượt đều 504 (MAL nghẽn) nên KHÔNG xác
    // nhận được là danh sách tập thật -> khai false, fetchEpisodes trả rỗng.
    // Trung thực theo chuẩn anilist: thiếu chắc chắn là tắt, để UI không hiện
    // danh sách tập chết.
    hasSeries: false,
    // Probe `top/anime?type=tv` và tham số lọc đều 504 (không verify được) và
    // Jikan không có endpoint liệt kê thể loại/quốc gia -> tắt hết filter.
    categoryFilter: false,
    countryFilter: false,
    yearFilter: false,
    typeFilter: false,
    // Feed khám phá là top cố định của MAL ("xem nhiều") — không đổi sort được,
    // để 1 mục -> UI ẩn hẳn menu sắp xếp (tránh nút chết).
    sorts: [SortOption.mostViewed],
    dubVi: false, // Chỉ là metadata, không có bản lồng tiếng Việt.
    subtitleVi: false, // Metadata thôi, không có phụ đề tiếng Việt.
  ),
  build: JikanBackend.new,
);

/// Client Jikan — REST GET truyền thống (JSON `{pagination,data}`), không key,
/// rate-limit ~3 req/s. Mọi request gửi `User-Agent` cho hợp lệ.
class JikanBackend extends MovieBackend with SourceHttp {
  JikanBackend({http.Client? client}) : httpClient = client ?? http.Client();

  @override
  final http.Client httpClient;
  @override
  List<String> get baseUrls => const [kJikanBaseUrl];
  @override
  String get logName => 'Jikan';

  final JikanMapper _map = const JikanMapper();

  @override
  Map<String, String> headers({required bool auth, required bool json}) => {
    'user-agent': kJikanUserAgent,
  };

  @override
  Future<dynamic> unwrap(http.Response res) async {
    // 504 = Jikan không nối được MAL upstream (mạng MAL nghẽn/refuse) — không
    // phải lỗi app; ném rõ để UI báo nguồn đang lỗi, không nuốt thành [].
    if (res.statusCode == 504 || res.statusCode == 429) {
      throw const ApiException('Jikan đang giới hạn tốc độ. Thử lại sau.');
    }
    if (res.statusCode != 200) {
      throw ApiException('Jikan trả lỗi HTTP ${res.statusCode}.');
    }
    return decodeBody(res);
  }

  /// Feed "Phim mới" = top anime của MAL (mặc định là xếp theo độ phổ biến).
  /// Không truyền tham số lọc (probe `type=tv` hay 504) — chỉ dùng feed gốc.
  @override
  Future<List<Movie>> fetchMovies({
    required MovieFilter filter,
    int page = 1,
  }) async {
    final data = await get(kJikanTopPath, {
      'limit': kJikanPageLimit,
      'page': page.toString(),
    });
    return _map.fromDataArray(data);
  }

  @override
  Future<List<Movie>> searchMovies(String keyword, {int page = 1}) async {
    final q = keyword.trim();
    if (q.isEmpty) return const [];
    // `?q=` là tham số tìm chính thức của Jikan (anime title).
    final data = await get(kJikanAnimePath, {
      'q': q,
      'limit': kJikanPageLimit,
      'page': page.toString(),
    });
    return _map.fromDataArray(data);
  }

  /// Chi tiết theo id MAL (số): `{data:{}}` object đơn (không bọc mảng).
  /// Body lạ/thiếu -> `Movie.unknown` để trang giữ bản đã có, không ném.
  @override
  Future<Movie> fetchMovieDetail(String id) async {
    final data = await get('$kJikanAnimePath/$id', const {});
    return _map.movie(data is JsonMap ? data : const {});
  }

  // ----------------------------------------------------------- Stream / tập
  // Probe `/anime/{id}/episodes` nhiều lượt đều 504 (MAL nghẽn) nên không xác
  // nhận được nó trả danh sách tập thật -> `hasSeries:false`; fetchEpisodes trả
  // rỗng nếu có bị gọi (interface bắt buộc), không nổ.
  @override
  Future<List<Episode>> fetchEpisodes(String movieId) async => const [];

  /// Metadata-only: không có link phát để resolve — trả về chính tập đó.
  @override
  Future<Episode> resolveStream(Episode episode) async => episode;

  // ------------------------------------------------- Thể loại / quốc gia
  // Không có endpoint liệt kê thể loại/quốc gia để lọc -> trả rỗng; cờ filter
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
