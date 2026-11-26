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
import 'ophim_mapper.dart';

/// Base API nhóm OPhim. `/v1/api/` là segment bắt buộc; mirror kkphim/nguonc/
/// phimapi chung một backend. `phimapi.com` chính mình vừa là một mirror.
const String _kBaseUrl = 'https://phimapi.com/v1/api';

/// Nguồn `phimapi.com` (nhóm ophim/kkphim/nguonc — mirror chung một backend).
const MovieSource kOphimSource = MovieSource(
  id: 'ophim',
  label: 'OPhim',
  host: 'phimapi.com',
  description: 'Phim Vietsub đa dạng: phim lẻ, phim bộ, anime',
  capabilities: SourceCapabilities(
    // Lọc "thể loại"/"quốc gia"/"năm" đi qua phân đoạn đường dẫn (`the-loai/..`,
    // `quoc-gia/..`, `nam/..`) — mỗi lần chỉ áp được MỘT tiêu chí. Không dựng
    // được phối hợp nhiều tiêu chí nên vẫn khai đúng là có — thanh lọc từng
    // tiêu chí một là dùng được, chỉ là không chồng 2 cái lên nhau.
    categoryFilter: true,
    countryFilter: true,
    yearFilter: true,
    // Sắp xếp: `sort_field`/`sort_type` chạy được trên mọi đường danh sách.
    // `newest` map về `_id` (mã phim mới nhất thêm vào) — không có "ngày ra"
    // thuần, nhưng `danh-sach/phim-moi` mặc định đã là mới cập nhật.
    sorts: SortOption.values,
    // Cả hai đều Vietsub — không tách được "phim lồng tiếng" riêng biệt nên
    // tắt để UI không hiện control chọn lồng tiếng chết.
    dubVi: false,
    subtitleVi: false,
  ),
  build: OphimBackend.new,
);

/// Client `phimapi.com` — envelope `{status, message, data}`; dữ liệu nằm trong
/// `data` (danh sách: `data.items`; chi tiết: `data.item`).
class OphimBackend extends MovieBackend with SourceHttp {
  OphimBackend({http.Client? client}) : httpClient = client ?? http.Client();

  @override
  final http.Client httpClient;
  @override
  List<String> get baseUrls => const [_kBaseUrl];
  @override
  String get logName => 'OPhim';

  static const int _pageSize = 24;

  final OphimMapper _map = const OphimMapper();

  @override
  Map<String, String> headers({required bool auth, required bool json}) => {
    // API không bắt buộc nhưng gửi UA trình duyệt cho ổn định, tránh lọt vào
    // danh sách bot bị giới hạn của một số mirror.
    'user-agent':
        'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 '
        '(KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36',
    'accept': 'application/json',
  };

  @override
  Future<dynamic> unwrap(http.Response res) async {
    final body = await decodeBody(res);
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw ApiException(
        (body is Map)
            ? Json.text(
                body['message'],
                or: 'Máy chủ trả về lỗi ${res.statusCode}.',
              )
            : 'Máy chủ trả về lỗi ${res.statusCode}.',
        statusCode: res.statusCode,
      );
    }
    // OPhim bọc dữ liệu trong `data` (`status` chỉ là chuỗi 'success').
    return body is Map ? body['data'] : body;
  }

  /// Lấy `items` từ `data` (danh sách/tìm kiếm). Rỗng nếu thiếu — parse không
  /// ném lỗi cho data trả về lạ.
  static List<dynamic> _items(dynamic data) =>
      data is Map && data['items'] is List ? data['items'] : const [];

  /// Tách path gốc + filter. Mỗi tiêu chí lọc chiếm một phân đoạn riêng
  /// (`the-loai/{slug}`, `quoc-gia/{slug}`, `nam/{year}`, `phim-le`/`phim-bo`).
  /// Không ghép được hai tiêu chí một request (`the-loai/x/quoc-gia/y` trả
  /// `status: false`) nên ưu tiên: thể loại > quốc gia > năm > loại phim.
  String _listPath(MovieFilter filter) {
    final category = filter.category;
    final country = filter.country;
    if (category.id.isNotEmpty) return 'the-loai/${_key(category)}';
    if (country.id.isNotEmpty) return 'quoc-gia/${_key(country)}';
    if (filter.year > 0) return 'nam/${filter.year}';
    if (filter.type == 1) return 'danh-sach/phim-le';
    if (filter.type == 2) return 'danh-sach/phim-bo';
    return 'danh-sach/phim-moi';
  }

  /// Đường dẫn lọc nhận **slug** (`the-loai/hanh-dong`); `id` của danh mục là
  /// mã `_id` dạng hash, ghép vào là 404.
  static String _key(Category c) => c.slug.isNotEmpty ? c.slug : c.id;

  Map<String, dynamic> _sortParam(SortOption sort) => switch (sort) {
    SortOption.mostViewed => {'sort_field': 'view', 'sort_type': 'desc'},
    // `_id` ~ mã phim, tăng dần theo thời điểm thêm — desc = phim mới nhất.
    SortOption.newest => {'sort_field': '_id', 'sort_type': 'desc'},
    // Mặc định nguồn (modified.time desc) — không cần tham số nào.
    SortOption.latest => const {},
  };

  // ---------------------------------------------------------------- Phim

  @override
  Future<List<Movie>> fetchMovies({
    required MovieFilter filter,
    int page = 1,
  }) async {
    final data = await get(_listPath(filter), {
      'limit': _pageSize,
      'page': page,
      ..._sortParam(filter.sort),
    });
    return _map.movies(_items(data));
  }

  @override
  Future<List<Movie>> searchMovies(String keyword, {int page = 1}) async {
    final q = keyword.trim();
    if (q.isEmpty) return const [];
    final data = await get('tim-kiem', {
      'keyword': q,
      'limit': _pageSize,
      'page': page,
    });
    return _map.movies(_items(data));
  }

  @override
  Future<Movie> fetchMovieDetail(String id) async {
    final data = await get('phim/$id', const {});
    // Chi tiết bọc trong `data.item` — trả rỗng nếu thiếu để trang không nổ.
    final item = data is Map ? data['item'] : null;
    return _map.movie(item is JsonMap ? item : const {});
  }

  // --------------------------------------------------------------- Tập

  /// Danh sách tập nằm trong `data.item.episodes[]`: mảng nhóm server
  /// `{server_name, server_data: [{name, slug, link_m3u8, link_embed}]}`.
  /// Gom mọi nhóm server thành một list, mỗi tập mang sẵn `streamUrl` (m3u8)
  /// nên player phát thẳng không cần resolve thêm.
  @override
  Future<List<Episode>> fetchEpisodes(String movieId) async {
    final data = await get('phim/$movieId', const {});
    final item = data is Map ? data['item'] : null;
    final servers = item is Map ? Json.objects(item['episodes']) : const [];
    final episodes = <Episode>[];
    for (final server in servers) {
      final serverName = Json.text(server['server_name']);
      for (final ep in Json.objects(server['server_data'])) {
        final mapped = _map
            .episode(ep)
            .copyWithServer(serverName)
            .withMovieId(movieId);
        episodes.add(mapped);
      }
    }
    // Xếp tập tăng dần (1..n) — server có thể trả lộn xộn giữa các nhóm.
    episodes.sort((a, b) => a.index.compareTo(b.index));
    return episodes;
  }

  /// Tập OPhim đã kèm `streamUrl` từ `fetchEpisodes` — truyền thẳng về.
  @override
  Future<Episode> resolveStream(Episode episode) async => episode;

  // ---------------------------------------------------- Thể loại / quốc gia

  @override
  Future<List<Category>> fetchCategories() async {
    final data = await get('the-loai', const {});
    return _map.categories(_items(data));
  }

  @override
  Future<List<Category>> fetchCountries() async {
    final data = await get('quoc-gia', const {});
    return _map.categories(_items(data));
  }

  @override
  void dispose() {
    httpClient.close();
  }
}
