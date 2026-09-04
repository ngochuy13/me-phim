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
import 'cinemeta_mapper.dart';
import 'cinemeta_site.dart';

/// Nguồn `Cinemeta` — index **metadata** phim theo IMDb của Stremio (giống OMDb:
/// tra cứu thông tin), không có link phát. Đủ tên/mô tả/thể loại/điểm/poster để
/// lấp thông tin phim quốc tế mà nguồn Việt (mamphim/ophim) hay thiếu.
///
/// Vì không phát được nên khai `streams:false` — UI ẩn hẳn play bar + danh sách
/// tập, chỉ hiện thông tin. resolveStream/fetchEpisodes vẫn hiện thực (interface
/// bắt buộc) nhưng trả rỗng, không bao giờ bị UI gọi.
const MovieSource kCinemetaSource = MovieSource(
  id: 'cinemeta',
  label: 'Cinemeta',
  host: 'v3-cinemeta.strem.io',
  description: 'Metadata IMDb qua Stremio (tra cứu phim quốc tế)',
  capabilities: SourceCapabilities(
    // Không phát được -> tắt hết stream/tập -> UI ẩn play bar.
    streams: false,
    search: true, // Search theo từ khoá chạy được.
    // Meta series expose `videos[]` (mùa/tập metadata) -> có phim bộ thật.
    hasSeries: true,
    // Catalog `top` KHÔNG hỗ trợ lọc thể loại/quốc gia/năm/loại (đã probe: chỉ
    // path `genre=` cũ hỏng redirect) -> tắt hết.
    categoryFilter: false,
    countryFilter: false,
    yearFilter: false,
    typeFilter: false,
    // Không có cách sắp xếp riêng — 1 mục là UI ẩn menu sắp xếp.
    sorts: [SortOption.latest],
    dubVi: false, // Chỉ có trailerYouTube, không phải bản lồng tiếng Việt.
    subtitleVi: false, // Metadata thôi, không có phụ đề tiếng Việt.
  ),
  build: CinemetaBackend.new,
);

/// Client `v3-cinemeta.strem.io` — JSON kiểu Stremio: danh sách `{metas:[]}`,
/// chi tiết `{meta:{}}`, không cần key. `/catalog` & `/meta` trả 307 sang tên
/// miền phụ — client mặc định tự follow nên không cần tự nhảy mirror.
class CinemetaBackend extends MovieBackend with SourceHttp {
  CinemetaBackend({http.Client? client}) : httpClient = client ?? http.Client();

  @override
  final http.Client httpClient;
  @override
  List<String> get baseUrls => const [kCinemetaBaseUrl];
  @override
  String get logName => 'Cinemeta';

  final CinemetaMapper _map = const CinemetaMapper();

  @override
  Map<String, String> headers({required bool auth, required bool json}) =>
      const {'accept': 'application/json'};

  @override
  Future<dynamic> unwrap(http.Response res) async {
    // Body không có trường lỗi nghiệp vụ riêng như OMDb — search hết kết quả/
    // type sai chỉ trả `{}`/`{metas:[]}`; byte thô decode thẳng là đủ.
    return decodeBody(res);
  }

  /// Danh sách "Phim mới" = catalog `top` của Cinemeta. Không có phân trang thật
  /// (mọi `page` đều trả cùng 50 phim đứng đầu) và không có lọc thể loại/năm/loại
  /// (các cờ filter=false) nên `page`/`filter` bỏ qua — cờ `healthy` tự lo khi
  /// mạng hỏng, không nuốt thành list rỗng.
  @override
  Future<List<Movie>> fetchMovies({
    required MovieFilter filter,
    int page = 1,
  }) async {
    final data = await get('$kCinemetaCatalogPath/movie/top.json', const {});
    return _map.metas(data);
  }

  @override
  Future<List<Movie>> searchMovies(String keyword, {int page = 1}) async {
    if (keyword.trim().isEmpty) return const [];
    // Tìm mặc định theo phim lẻ (`movie`) như omdb. Không có phân trang thật ->
    // bỏ qua `page`.
    final type = 'movie';
    final data = await get(
      '$kCinemetaCatalogPath/$type/top/$kCinemetaSearchMarker${Uri.encodeComponent(keyword)}.json',
      const {},
    );
    return _map.metas(data);
  }

  /// Chi tiết theo id IMDb. QUIRK đã probe: `/meta/<type>/<id>` trả theo đúng
  /// `<type>` — ghi `series` cho phim lẻ trả `{}`, ghi `movie` cho phim bộ trả
  /// **phim khác** (cùng id, dữ liệu méo). Interface chỉ có id, không có type —
  /// nên thử `series` trước (khoảng nửa meta là phim bộ): nếu trả rỗng thì chắc
  /// là phim lẻ -> quay lại `movie`. `{}` -> trả `Movie.unknown` để trang chi
  /// tiết giữ bản đã có (detail_page chỉ thay khi `title.isNotEmpty`), không ném.
  @override
  Future<Movie> fetchMovieDetail(String id) async {
    final series = await get('$kCinemetaMetaPath/series/$id.json', const {});
    if (series is JsonMap && series['meta'] is JsonMap) {
      return _map.fromMeta(series['meta'] as JsonMap);
    }
    final movie = await get('$kCinemetaMetaPath/movie/$id.json', const {});
    final meta = movie is JsonMap ? movie['meta'] : null;
    if (meta is! JsonMap || meta.isEmpty) return Movie.unknown;
    return _map.fromMeta(meta);
  }

  // ----------------------------------------------------------- Stream / tập
  // Metadata-only: `videos[]` của series chỉ là metadata tập (tên/số/ngày), KHÔNG
  // phải link phát. Interface bắt buộc nên phải hiện thực — trả rỗng/mình-nó để
  // khi vô tình bị gọi cũng không nổ; cờ `streams:false` đảm bảo UI không gọi tới.
  @override
  Future<List<Episode>> fetchEpisodes(String movieId) async => const [];

  @override
  Future<Episode> resolveStream(Episode episode) async => episode;

  // ------------------------------------------------- Thể loại / quốc gia
  // Cinemeta không có endpoint liệt kê thể loại/quốc gia để lọc — trả rỗng; cờ
  // filter `false` nên Home không đụng tới.
  @override
  Future<List<Category>> fetchCategories() async => const [];

  @override
  Future<List<Category>> fetchCountries() async => const [];

  @override
  void dispose() {
    httpClient.close();
  }
}
