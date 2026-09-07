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
import 'tvmaze_mapper.dart';
import 'tvmaze_site.dart';

/// Nguồn `TVmaze` — chỉ mục **metadata phim bộ/TV** phổ quát (không có phim lẻ),
/// không có link phát. Giống cinemeta/episodate: chỉ tra cứu thông tin nước
/// ngoài (tên/ảnh/mô tả/thể loại/điểm/network) mà nguồn Việt hay thiếu.
///
/// Có `/shows/{id}/episodes` trả metadata **từng tập** thật nên khai
/// `hasSeries:true` trung thực + map `fetchEpisodes` sang đó — nhưng đó là
/// metadata tập (số/tên/mùa), không có link phát nên `streams` vẫn `false`
/// (UI ẩn play bar; phim bộ hiện danh sách tập như thông tin).
const MovieSource kTvmazeSource = MovieSource(
  id: 'tvmaze',
  label: 'TVmaze',
  host: 'api.tvmaze.com',
  description: 'Metadata phim bộ/TV quốc tế (Không phát được)',
  capabilities: SourceCapabilities(
    // Không có link phát -> tắt stream -> UI ẩn play bar "Xem ngay".
    streams: false,
    search: true, // `/search/shows?q=` tìm phim chạy được (đã probe).
    // `/shows/{id}/episodes` trả danh sách tập thật -> là phim bộ, trung thực.
    hasSeries: true,
    // Chỉ có phim bộ/TV — lọc lẻ/bộ vô nghĩa.
    typeFilter: false,
    // Không có endpoint liệt kê thể loại/quốc gia để lọc -> tắt (genres[]/network
    // chỉ là dữ liệu trên từng phim, không phải danh mục lọc).
    categoryFilter: false,
    countryFilter: false,
    // `/shows?page=` không lọc được theo năm -> tắt.
    yearFilter: false,
    // Feed `/shows?page=` không phải sort có nghĩa — 1 mục là UI ẩn menu sắp xếp.
    sorts: [SortOption.latest],
    dubVi: false, // Metadata thôi, không có bản lồng tiếng Việt.
    subtitleVi: false, // Metadata thôi, không có phụ đề tiếng Việt.
  ),
  build: TvmazeBackend.new,
);

/// Client `api.tvmaze.com` — JSON phẳng, không cần key, CORS mở. Mỗi endpoint
/// là một path; tham số lẻ (trang/từ khoá) đổ vào query.
class TvmazeBackend extends MovieBackend with SourceHttp {
  TvmazeBackend({http.Client? client}) : httpClient = client ?? http.Client();

  @override
  final http.Client httpClient;
  @override
  List<String> get baseUrls => const [kTvmazeBaseUrl];
  @override
  String get logName => 'TVmaze';

  final TvmazeMapper _map = const TvmazeMapper();

  @override
  Map<String, String> headers({required bool auth, required bool json}) =>
      const {'accept': 'application/json'};

  @override
  Future<dynamic> unwrap(http.Response res) async {
    // Body không có trường lỗi nghiệp vụ riêng — search hết kết quả trả mảng
    // rỗng, page hết trả 404 (xử lý dưới); byte thô decode thẳng là đủ.
    return decodeBody(res);
  }

  /// Feed "Phim mới" = chỉ mục `/shows?page=` — danh sách mọi show, phân trang
  /// theo chỉ số thật. Page lệch (>= cuối) trả 404 -> xem như hết, về rỗng.
  /// Filter/bộ lọc không áp được ở endpoint này nên bỏ qua (các cờ false).
  @override
  Future<List<Movie>> fetchMovies({
    required MovieFilter filter,
    int page = 1,
  }) async {
    // TVmaze đếm page bắt đầu từ 0 (trang đầu = page 0).
    final index = page - 1;
    final data = await get(kTvmazeShowsPath, {'page': index});
    // Page ngoài phạm vi trả 404 -> decodeBody trả null -> shows() về rỗng;
    // lỗi mạng thật -> SourceHttp ném ApiException như mọi nguồn.
    return _map.shows(data);
  }

  /// Tìm theo từ khoá — `/search/shows?q=`. Trả `[{score, show}]` -> mapper
  /// bóc layer `show`. Không có phân trang (TVmaze trả mọi kết quả một lần) ->
  /// bỏ qua `page`.
  @override
  Future<List<Movie>> searchMovies(String keyword, {int page = 1}) async {
    final q = keyword.trim();
    if (q.isEmpty) return const [];
    final data = await get(kTvmazeSearchPath, {'q': q});
    return _map.search(data);
  }

  /// Chi tiết theo id số: `/shows/{id}`. Show lạ -> `Movie.unknown` để trang
  /// giữ bản đã có (detail_page chỉ thay khi `title.isNotEmpty`), không ném.
  @override
  Future<Movie> fetchMovieDetail(String id) async {
    final data = await get('$kTvmazeDetailPath/$id', const {});
    return data is JsonMap ? _map.movie(data) : Movie.unknown;
  }

  // ----------------------------------------------------------- Stream / tập
  // `/shows/{id}/episodes` trả metadata tập thật (mùa/số/tên) — map vào danh
  // sách tập để phim bộ hiện đủ tên tập như thông tin. KHÔNG có link phát trong
  // đó (chỉ metadata), cờ `streams:false` đảm bảo UI không hiện nút phát chết.
  @override
  Future<List<Episode>> fetchEpisodes(String movieId) async {
    try {
      final data = await get(
        '$kTvmazeDetailPath/$movieId/$kTvmazeEpisodesPath',
        const {},
      );
      // /episodes trả theo thứ tự season/number — mapper giữ nguyên thứ tự.
      return Json.objects(data).map(_map.episode).toList();
    } on ApiException {
      // Lỗi mạng/phim không có tập -> không nổ, trả rỗng (danh sách tập phụ).
      // UI chỉ tra khi mở từ nguồn này và cờ streams:false nên không hiện gì.
      return const [];
    }
  }

  /// Metadata-only: không có link phát để resolve — trả về chính tập đó.
  @override
  Future<Episode> resolveStream(Episode episode) async => episode;

  // ------------------------------------------------- Thể loại / quốc gia
  // Không có endpoint liệt kê thể loại/quốc gia để lọc — trả rỗng; cờ filter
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
