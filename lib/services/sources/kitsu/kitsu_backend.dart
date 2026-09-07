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
import 'kitsu_mapper.dart';
import 'kitsu_site.dart';

/// Nguồn `Kitsu` — index **metadata anime** (JSON:API, không key). Không có link
/// phát; chỉ lấp thông tin anime (tên/ảnh/mô tả/điểm) mà nguồn Việt hay thiếu.
///
/// Có `/anime/{id}/episodes` trả metadata **từng tập** thật (kiểm chứng bằng
/// curl) nên khai `hasSeries:true` thành thật + map `fetchEpisodes` sang đó —
/// nhưng đó chỉ là metadata tập, không có link phát nên `streams` vẫn `false`
/// (UI ẩn play bar; danh sách tập của phim bộ hiện tên/số tập như thông tin).
const MovieSource kKitsuSource = MovieSource(
  id: 'kitsu',
  label: 'Kitsu',
  host: 'kitsu.io',
  description: 'Metadata anime (Không phát được)',
  capabilities: SourceCapabilities(
    // Không có link phát -> tắt stream -> UI ẩn play bar "Xem ngay".
    streams: false,
    search: true, // `filter[text]=` tìm anime chạy được (đã probe).
    // `/anime/{id}/episodes` trả danh sách tập thật -> là phim bộ, trung thực.
    hasSeries: true,
    // Không có endpoint liệt kê thể loại/quốc gia để lọc -> tắt.
    categoryFilter: false,
    countryFilter: false,
    // `filter[year]=` chạy được (đã probe) -> bật lọc năm.
    yearFilter: true,
    // `filter[subtype]=movie` chạy được -> bật lọc loại phim (lẻ/bộ).
    typeFilter: true,
    // `sort=-user_count` (xem nhiều) / `-createdAt` (mới) chạy được -> bật 2.
    sorts: [SortOption.mostViewed, SortOption.newest],
    dubVi: false, // Chỉ là metadata, không có bản lồng tiếng Việt.
    subtitleVi: false, // Metadata thôi, không có phụ đề tiếng Việt.
  ),
  build: KitsuBackend.new,
);

/// Client `kitsu.io/api/edge` — JSON:API. Mọi request phải mang header
/// `Accept: application/vnd.api+json` + `User-Agent` (thiếu là API trả 403);
/// rate-limit chặt nên tập fixture ổn định, không gọi dồn dập.
class KitsuBackend extends MovieBackend with SourceHttp {
  KitsuBackend({http.Client? client}) : httpClient = client ?? http.Client();

  @override
  final http.Client httpClient;
  @override
  List<String> get baseUrls => const [kKitsuBaseUrl];
  @override
  String get logName => 'Kitsu';

  final KitsuMapper _map = const KitsuMapper();

  @override
  Map<String, String> headers({required bool auth, required bool json}) => {
    // Hai header bắt buộc của Kitsu — gửi mọi request (xem kitsu_site.dart).
    'accept': kKitsuAccept,
    'user-agent': kKitsuUserAgent,
  };

  @override
  Future<dynamic> unwrap(http.Response res) async {
    // Kitsu trả 200 khi còn rate; 429 khi quá tay (bị chặn). Trả 429 -> ném rõ
    // lỗi để UI báo nguồn đang nghẽn thay vì im lặng thành list rỗng.
    if (res.statusCode == 429) {
      throw const ApiException('Kitsu đang giới hạn tốc độ. Thử lại sau.');
    }
    return decodeBody(res);
  }

  Map<String, dynamic> _page(int page) => {
    // JSON:API phân trang theo offset (không phải number) — offset = (page-1)*limit.
    'page[limit]': kKitsuPageLimit,
    'page[offset]': ((page - 1) * int.parse(kKitsuPageLimit)).toString(),
  };

  String _sortParam(SortOption sort) => switch (sort) {
    // Kitsu không có "mới cập nhật"; `-user_count` (xem nhiều) là sort gốc tốt
    // nhất cho feed, `-createdAt` là phim mới thêm. default về xem nhiều.
    SortOption.mostViewed => '-user_count',
    SortOption.newest => '-createdAt',
    SortOption.latest => '-user_count',
  };

  /// Feed "Phim mới" = anime nổi bật `sort=-user_count` (mặc định). Áp lọc năm
  /// (`filter[year]`) và loại (`filter[subtype]`) nếu người dùng bật — Kitsu làm
  /// được phối hợp nhiều tiêu chí (khác ophim phải chọn một).
  @override
  Future<List<Movie>> fetchMovies({
    required MovieFilter filter,
    int page = 1,
  }) async {
    final query = {
      'sort': _sortParam(filter.sort),
      ..._page(page),
      // year > 0 thì lọc theo năm phát hành (đã probe ra đúng).
      if (filter.year > 0) 'filter[year]': filter.year.toString(),
      // type 1 -> lọc subtype movie phim lẻ, 2 -> TV phim bộ (đã probe).
      if (filter.type == 1) 'filter[subtype]': 'movie',
      if (filter.type == 2) 'filter[subtype]': 'TV',
    };
    final data = await get(kKitsuAnimePath, query);
    return _map.fromDataArray(data);
  }

  @override
  Future<List<Movie>> searchMovies(String keyword, {int page = 1}) async {
    final q = keyword.trim();
    if (q.isEmpty) return const [];
    // `filter[text]=` là tìm theo từ khoá chính của Kitsu.
    final data = await get(kKitsuAnimePath, {
      'filter[text]': q,
      ..._page(page),
    });
    return _map.fromDataArray(data);
  }

  /// Chi tiết theo id số: `{data:{attributes:..}}` object đơn (không bọc mảng).
  /// Body lạ/thiếu -> `Movie.unknown` để trang giữ bản đã có, không ném.
  @override
  Future<Movie> fetchMovieDetail(String id) async {
    final data = await get('$kKitsuAnimePath/$id', const {});
    return _map.movie(data is JsonMap ? data : const {});
  }

  // ----------------------------------------------------------- Stream / tập
  // `/anime/{id}/episodes` trả metadata tập thật (số/tên) — map vào danh sách
  // tập để phim bộ hiện đủ tên tập như thông tin. KHÔNG có link phát trong đó
  // (chỉ metadata), cờ `streams:false` đảm bảo UI không hiện nút phát chết.
  @override
  Future<List<Episode>> fetchEpisodes(String movieId) async {
    final data = await get('$kKitsuAnimePath/$movieId/episodes', const {});
    final out = _map.episodes(data is JsonMap ? data['data'] : const []);
    // Kitsu liệt kê tập theo number tuyệt đối (không reset theo mùa) — xếp tăng
    // dần để hiển thị đúng thứ tự.
    out.sort((a, b) => a.index.compareTo(b.index));
    return out;
  }

  /// Metadata-only: không có link phát để resolve — trả về chính tập đó.
  @override
  Future<Episode> resolveStream(Episode episode) async => episode;

  // ------------------------------------------------- Thể loại / quốc gia
  // Không có endpoint liệt kê thể loại/quốc gia để lọc (genre là quan hệ theo
  // từng phim, không phải danh mục) — trả rỗng; cờ filter `false` nên Home
  // không đụng tới.
  @override
  Future<List<Category>> fetchCategories() async => const [];

  @override
  Future<List<Category>> fetchCountries() async => const [];

  @override
  void dispose() {
    httpClient.close();
  }
}
