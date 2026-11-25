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
import 'maccms_mapper.dart';
import 'maccms_site.dart';

/// Khả năng chung của các nguồn hoạt hình AI: một mục duy nhất, mới cập nhật
/// trước, không thể loại/quốc gia/năm để lọc, không có tiếng Việt.
const SourceCapabilities _kAiCapabilities = SourceCapabilities(
  search: true,
  hasSeries: false,
  categoryFilter: false,
  countryFilter: false,
  yearFilter: false,
  sorts: [SortOption.latest],
  dubVi: false,
  subtitleVi: false,
);

/// Lượng Tử — hoạt hình AI (AI漫剧).
const MovieSource kLziAiSource = MovieSource(
  id: 'lziapi', // ⚠️ KHÔNG đổi sau khi phát hành
  label: 'Lượng Tử AI',
  host: 'cj.lziapi.com',
  description: 'Hoạt hình AI Trung Quốc · tiếng Trung, không phụ đề',
  capabilities: _kAiCapabilities,
  build: _buildLzi,
);

/// Bạo Phong — hoạt hình AI (AI漫剧).
const MovieSource kBfzyAiSource = MovieSource(
  id: 'bfzyapi', // ⚠️ KHÔNG đổi sau khi phát hành
  label: 'Bạo Phong AI',
  host: 'bfzyapi.com',
  description: 'Hoạt hình AI Trung Quốc · tiếng Trung, không phụ đề',
  capabilities: _kAiCapabilities,
  build: _buildBfzy,
);

MovieBackend _buildLzi() => MacCmsBackend(site: kLziAiSite);
MovieBackend _buildBfzy() => MacCmsBackend(site: kBfzyAiSite);

/// Client resource site MacCMS, khoá vào đúng một mục ([MacCmsSite.typeId]).
class MacCmsBackend extends MovieBackend with SourceHttp {
  MacCmsBackend({required this.site, http.Client? client})
    : httpClient = client ?? http.Client();

  final MacCmsSite site;
  final MacCmsMapper _map = const MacCmsMapper();

  @override
  final http.Client httpClient;
  @override
  List<String> get baseUrls => [site.baseUrl];
  @override
  String get logName => site.logName;

  @override
  Map<String, String> headers({required bool auth, required bool json}) => {
    'user-agent':
        'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 '
        '(KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36',
    'accept': 'application/json',
  };

  /// Envelope `{code, msg, page, pagecount, total, list[]}` — trả cả map, mỗi
  /// lời gọi tự lấy `list`.
  @override
  Future<dynamic> unwrap(http.Response res) async {
    final body = await decodeBody(res);
    if (res.statusCode < 200 || res.statusCode >= 300 || body is! Map) {
      throw ApiException(
        'Máy chủ trả về lỗi ${res.statusCode}.',
        statusCode: res.statusCode,
      );
    }
    return body;
  }

  /// Mục của đúng [MacCmsSite.typeId]. Tìm kiếm bỏ qua `t` nên lọc lại ở đây;
  /// mục thiếu `type_id` thì coi như cùng mục (danh sách theo `t` không trả lạc).
  List<JsonMap> _items(dynamic data) => [
    for (final item in Json.objects(data is Map ? data['list'] : null))
      if (Json.integer(item['type_id'], or: site.typeId) == site.typeId) item,
  ];

  // ---------------------------------------------------------------- Phim

  @override
  Future<List<Movie>> fetchMovies({
    required MovieFilter filter,
    int page = 1,
  }) async => _map.movies(_items(await get('', site.listQuery(page))));

  @override
  Future<List<Movie>> searchMovies(String keyword, {int page = 1}) async {
    final q = keyword.trim();
    if (q.isEmpty) return const [];
    return _map.movies(_items(await get('', site.searchQuery(q, page))));
  }

  @override
  Future<Movie> fetchMovieDetail(String id) async =>
      _map.movie(await _detail(id));

  Future<JsonMap> _detail(String id) async {
    final list = Json.objects((await get('', site.detailQuery(id)))['list']);
    if (list.isEmpty) throw const ApiException('Không tìm thấy phim.');
    return list.first;
  }

  // --------------------------------------------------------------- Tập

  /// Tập đã kèm link m3u8 trong chi tiết — player phát thẳng.
  @override
  Future<List<Episode>> fetchEpisodes(String movieId) async => [
    for (final ep in MacCmsMapper.playableEpisodes(await _detail(movieId)))
      _map.episode(ep).withMovieId(movieId),
  ];

  @override
  Future<Episode> resolveStream(Episode episode) async => episode;

  // ---------------------------------------------------- Thể loại / quốc gia

  /// Một mục duy nhất — không có gì để lọc.
  @override
  Future<List<Category>> fetchCategories() async => const [];

  @override
  Future<List<Category>> fetchCountries() async => const [];

  @override
  void dispose() => httpClient.close();
}
