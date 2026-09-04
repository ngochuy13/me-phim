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
import 'episodate_mapper.dart';
import 'episodate_site.dart';

/// Nguồn `Episodate` — **metadata thuần** (tra thông tin phim bộ/TV quốc tế),
/// không có link phát. Giống omdb ở chỗ chỉ để "tra cứu": đủ tên/mô tả/thể loại/
/// điểm/network để lấp thông tin phim nước ngoài mà nguồn Việt thiếu.
///
/// Khác omdb: Episodate **chỉ có phim bộ/TV** (không có phim lẻ) và expose một
/// feed "most popular" thật sự — nên `fetchMovies` trỏ thẳng về đó (omdb phải
/// mẹo dùng từ khoá). Vì không phát được nên khai `streams:false` — UI ẩn hẳn
/// play bar + danh sách tập, chỉ hiện thông tin.
const MovieSource kEpisodateSource = MovieSource(
  id: 'episodate',
  label: 'Episodate',
  host: 'www.episodate.com',
  description: 'Metadata phim bộ/TV quốc tế (tra cứu)',
  capabilities: SourceCapabilities(
    // Không phát được -> tắt hết stream/tập -> UI ẩn play bar.
    streams: false,
    search: true,
    // Episodate expose episodes[] (mùa/tập metadata) -> là phim bộ thật.
    hasSeries: true,
    // Không có endpoint liệt kê thể loại/quốc gia để lọc — tắt.
    categoryFilter: false,
    countryFilter: false,
    // Không có tham số lọc năm riêng — tắt (khác omdb vì omdb có `y=`).
    yearFilter: false,
    typeFilter: false, // Chỉ có phim bộ — lọc lẻ/bộ vô nghĩa.
    // Không có cách sắp xếp riêng — 1 mục là UI ẩn menu sắp xếp.
    sorts: [SortOption.latest],
    dubVi: false,
    subtitleVi: false,
  ),
  build: EpisodateBackend.new,
);

/// Client `www.episodate.com/api` — JSON phẳng `tv_shows[]` / `tvShow`, không
/// cần key, CORS mở. Mỗi endpoint là một path; tham số lẻ (trang/từ khoá/slug)
/// đổ vào query.
class EpisodateBackend extends MovieBackend with SourceHttp {
  EpisodateBackend({http.Client? client})
    : httpClient = client ?? http.Client();

  @override
  final http.Client httpClient;
  @override
  List<String> get baseUrls => const [kEpisodateBaseUrl];
  @override
  String get logName => 'Episodate';

  final EpisodateMapper _map = const EpisodateMapper();

  @override
  Map<String, String> headers({required bool auth, required bool json}) =>
      const {'accept': 'application/json'};

  @override
  Future<dynamic> unwrap(http.Response res) async {
    // Episodate lúc nào cũng trả 200 kể cả lỗi nghiệp vụ (search hết kết quả ra
    // `tv_shows:[]`, slug sai ra `tvShow:[]`) — không có trường "Response" như
    // omdb nên không cần bóc lỗi từ body; byte thô decode thẳng là đủ.
    return decodeBody(res);
  }

  /// `fetchMovies` trỏ thẳng endpoint `most-popular` — đây là feed "xem nhiều"
  /// thật của Episodate (better hơn mẹo từ khoá của omdb). Episodate không có
  /// lọc thể loại/quốc gia/năm nên bỏ qua thẳng `filter` (các cờ filter=false).
  @override
  Future<List<Movie>> fetchMovies({
    required MovieFilter filter,
    int page = 1,
  }) async {
    final data = await get(kEpisodateMostPopularPath, {'page': page});
    return _movies(data);
  }

  @override
  Future<List<Movie>> searchMovies(String keyword, {int page = 1}) async {
    if (keyword.trim().isEmpty) return const [];
    final data = await get(kEpisodateSearchPath, {'q': keyword, 'page': page});
    return _movies(data);
  }

  /// Bóc `tv_shows[]` — rỗng khi không có kết quả; parse không ném lỗi cho body
  /// lạ (Json.objects bỏ qua phần tử không phải object).
  List<Movie> _movies(dynamic data) {
    final items = data is JsonMap ? data['tv_shows'] : null;
    return items is List
        ? Json.objects(items).map(_map.fromList).toList()
        : const [];
  }

  /// Chi tiết theo permalink (slug). `tvShow` lạ là `[]` (không phải object) —
  /// trả `Movie.unknown` để trang chi tiết giữ bản đã có (detail_page chỉ thay
  /// khi `title.isNotEmpty`), không ném lỗi.
  @override
  Future<Movie> fetchMovieDetail(String id) async {
    final data = await get(kEpisodateDetailPath, {'q': id});
    final tvShow = data is JsonMap ? data['tvShow'] : null;
    if (tvShow is! JsonMap) return Movie.unknown;
    return _map.movie(tvShow);
  }

  // ----------------------------------------------------------- Stream / tập
  // Metadata-only: không có link phát. Interface bắt buộc nên phải hiện thực —
  // trả rỗng/mình-nó để khi vô tình bị gọi cũng không nổ; cờ `streams:false`
  // đảm bảo UI không bao giờ gọi tới (chỉ hiện thông tin, ẩn play bar).
  @override
  Future<List<Episode>> fetchEpisodes(String movieId) async => const [];

  @override
  Future<Episode> resolveStream(Episode episode) async => episode;

  // ------------------------------------------------- Thể loại / quốc gia
  // Không có endpoint liệt kê thể loại/quốc gia — trả rỗng; cờ filter `false`
  // nên Home không đụng tới.
  @override
  Future<List<Category>> fetchCategories() async => const [];

  @override
  Future<List<Category>> fetchCountries() async => const [];

  @override
  void dispose() {
    httpClient.close();
  }
}
