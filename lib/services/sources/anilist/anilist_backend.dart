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
import 'anilist_mapper.dart';
import 'anilist_site.dart';

/// Nguồn `AniList` — index **metadata anime** (GraphQL, không key). Không có link
/// phát; chỉ lấp thông tin anime (tên/ảnh/mô tả/điểm/format/số tập) mà nguồn Việt
/// cũng như Kitsu (chỉ có thể loại + điểm) hay thiếu.
///
/// Khác ophim/mamphim phát được: cờ `streams:false` để UI ẩn play bar — resolve
/// stream/ép vẫn hiện thực (interface bắt buộc) nhưng trả mình-nó/rỗng, không bao
/// giờ bị UI gọi (giống omdb).
///
/// `hasSeries:false` dù AniList có `format`/`episodes` (số tập): những field đó chỉ
/// là **metadata** giúp dán nhãn "Tập x/x" lên thẻ, KHÔNG phải danh sách tập thật
/// để mở phát (query cơ sở `Media` không expose `episodes[]`). Không có danh sách
/// tập nên khai `false` và `fetchEpisodes` trả `[]` — trung thực theo chuẩn Kitsu.
const MovieSource kAnilistSource = MovieSource(
  id: 'anilist',
  label: 'AniList',
  host: 'graphql.anilist.co',
  description: 'Metadata anime (Không phát được)',
  capabilities: SourceCapabilities(
    // Không có link phát -> tắt stream -> UI ẩn play bar "Xem ngay".
    streams: false,
    search: true, // `media(search:$s)` tìm anime chạy được (đã probe).
    // `episodes` chỉ là SỐ tập metadata, không phải danh sách ép thật -> không bộ.
    hasSeries: false,
    // Không có endpoint liệt kê thể loại/quốc gia để lọc -> tắt.
    categoryFilter: false,
    countryFilter: false,
    // `seasonYear:$year` lọc theo năm phát hành chạy được (đã probe) -> bật.
    yearFilter: true,
    // `format_in:[...]` (TV/OVA/ONA/SPECIAL = bộ) / `format_:MOVIE` = lẻ -> bật.
    typeFilter: true,
    // `POPULARITY_DESC` (xem nhiều) / `START_DATE_DESC` (mới) / `TRENDING_DESC`
    // (đang hot) đều chạy được (đã probe) -> bật 3 sort.
    sorts: [SortOption.mostViewed, SortOption.newest, SortOption.latest],
    dubVi: false, // Chỉ là metadata, không có bản lồng tiếng Việt.
    subtitleVi: false, // Metadata thôi, không có phụ đề tiếng Việt.
  ),
  build: AnilistBackend.new,
);

/// Client AniList — GraphQL POST-only, mọi gọi đi qua `SourceHttp.post` (body
/// JSON, không key). Lỗi về trong body `errors[]` chứ không phải HTTP status.
class AnilistBackend extends MovieBackend with SourceHttp {
  AnilistBackend({http.Client? client}) : httpClient = client ?? http.Client();

  @override
  final http.Client httpClient;
  @override
  List<String> get baseUrls => const [kAnilistBaseUrl];
  @override
  String get logName => 'AniList';

  final AnilistMapper _map = const AnilistMapper();

  @override
  Map<String, String> headers({required bool auth, required bool json}) => {
    // GraphQL bắt buộc cả hai để nhận body JSON; không cần key.
    'accept': 'application/json',
    'content-type': 'application/json',
  };

  @override
  Future<dynamic> unwrap(http.Response res) async {
    final body = await decodeBody(res);
    // AniList lúc nào cũng trả HTTP 200 — lỗi thật (query sai/rate-limit) nằm
    // trong body `errors[]`. Ném rõ để UI báo nguồn đang hỏng thay vì list rỗng.
    if (body is JsonMap && body['errors'] is List) {
      final errs = Json.objects(body['errors']);
      final msg = errs.isEmpty ? '' : Json.text(errs.first['message']);
      throw ApiException(msg.isEmpty ? 'AniList trả về lỗi.' : msg);
    }
    return body;
  }

  /// Field search chỉ dùng cho search; discovery truyền `null` -> bỏ qua.
  Map<String, dynamic> _variables({
    String? search,
    required SortOption sort,
    required int page,
    required MovieFilter filter,
  }) => {
    's': ?search,
    'sort': [_sortParam(sort)],
    'page': page,
    'year': filter.year > 0 ? filter.year : null,
    if (!_isAllTypes(filter.type)) 'formats': _types(filter.type),
  };

  /// type 0 = tất cả. Không lọc bằng `format_in:[]` vì AniList **đã probe**: gửi
  /// list rỗng làm mọi `media` về `[]` (cả feed discovery, lẫn khi kèm search).
  /// Chỉ gắn biến `formats` khi người dùng chọn lẻ/bộ; MOVIE = lẻ, còn lại bộ.
  static bool _isAllTypes(int type) => type != 1 && type != 2;

  static List<String> _types(int type) => switch (type) {
    1 => const ['MOVIE'],
    _ => const ['TV', 'TV_SHORT', 'OVA', 'ONA', 'SPECIAL'],
  };

  /// Sort AniList — gom sort theo tham số `[MediaSort]`, không có sort "mới cập
  /// nhật" đúng nghĩa nên `latest` ánh về trending (đang hot) làm khám phá.
  static String _sortParam(SortOption sort) => switch (sort) {
    SortOption.mostViewed => 'POPULARITY_DESC',
    SortOption.newest => 'START_DATE_DESC',
    SortOption.latest => 'TRENDING_DESC',
  };

  /// Discovery "Phim mới" = anime nổi bật `POPULARITY_DESC` (sort mặc định). Áp
  /// lọc năm (`seasonYear`) và loại (`format_in`) nếu người dùng bật — AniList làm
  /// được phối hợp nhiều tiêu chí, khác ophim phải chọn một.
  @override
  Future<List<Movie>> fetchMovies({
    required MovieFilter filter,
    int page = 1,
  }) async {
    final data = await post('', {
      'query': kAnilistDiscoverQuery,
      'variables': _variables(sort: filter.sort, page: page, filter: filter),
    });
    return _map.fromPage(data);
  }

  @override
  Future<List<Movie>> searchMovies(String keyword, {int page = 1}) async {
    final q = keyword.trim();
    if (q.isEmpty) return const [];
    final data = await post('', {
      'query': kAnilistSearchQuery,
      'variables': _variables(
        search: q,
        sort: SortOption.mostViewed,
        page: page,
        filter: const MovieFilter(),
      ),
    });
    return _map.fromPage(data);
  }

  /// Chi tiết theo id (AniList id số -> `Int`). Body `data.Media` null/thiếu ->
  /// `Movie.unknown` để trang chi tiết giữ bản đã có, không ném.
  @override
  Future<Movie> fetchMovieDetail(String id) async {
    final data = await post('', {
      'query': kAnilistDetailQuery,
      'variables': {'id': int.tryParse(id) ?? 0},
    });
    return _map.movie(data is JsonMap ? data : const {});
  }

  // ----------------------------------------------------------- Stream / tập
  // `fetchEpisodes` interface bắt buộc nhưng AniList không có danh sách tập thật
  // (chỉ `episodes` là số metadata) nên trả rỗng — cờ `hasSeries:false` đảm bảo
  // UI không bao giờ gọi; nếu vô tình bị gọi cũng không nổ.
  @override
  Future<List<Episode>> fetchEpisodes(String movieId) async => const [];

  /// Metadata-only: không có link phát để resolve — trả về chính tập đó.
  @override
  Future<Episode> resolveStream(Episode episode) async => episode;

  // ------------------------------------------------- Thể loại / quốc gia
  // Không có endpoint liệt kê thể loại/quốc gia để lọc (genre là field theo từng
  // phim, không phải danh mục) — trả rỗng; cờ filter `false` nên Home không đụng.
  @override
  Future<List<Category>> fetchCategories() async => const [];

  @override
  Future<List<Category>> fetchCountries() async => const [];

  @override
  void dispose() {
    httpClient.close();
  }
}
