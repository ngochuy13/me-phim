import 'dart:convert';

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
import '../../source/source_mapper.dart';
import 'mamphim_mapper.dart';

/// Base API — tìm ra từ recon (xem `doc/sources/mamphim.md`). `/api/v1/` là
/// segment bắt buộc, thiếu nó là 404 "Cannot GET".
const String _kBaseUrl = 'https://api.mamphim.site/api/v1';

/// Nguồn `mamphim.space`.
const MovieSource kMamphimSource = MovieSource(
  id: 'mamphim',
  label: 'MamPhim',
  host: 'api.mamphim.site',
  description: 'Phim Vietsub đa dạng: phim lẻ, phim bộ, anime',
  capabilities: SourceCapabilities(
    // Xếp theo `view` (xem nhiều) là thứ tự nguồn hiểu rõ; 2 mục còn lại map
    // lỏng nhưng nguồn coi như khoá lạ -> về mặc định, vô hại.
    sorts: SortOption.values,
  ),
  build: MamphimBackend.new,
);

/// Client `api.mamphim.site` (Node, envelope `{status, message, result}`).
class MamphimBackend extends MovieBackend with SourceHttp {
  MamphimBackend({http.Client? client}) : httpClient = client ?? http.Client();

  @override
  final http.Client httpClient;
  @override
  List<String> get baseUrls => const [_kBaseUrl];
  @override
  String get logName => 'MamPhim';

  final SourceMapper _map = const MamphimMapper();

  static const int _pageSize = 20;

  @override
  Map<String, String> headers({required bool auth, required bool json}) => {
    'accept': 'application/json',
    // Cloudflare chặn UA rỗng —— gửi UA trình duyệt thật + locale vi.
    'user-agent':
        'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 '
        '(KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36',
    'accept-language': 'vi,vi-VN;q=0.9,en;q=0.8',
    if (json) 'content-type': 'application/json',
  };

  @override
  Future<dynamic> unwrap(http.Response res) async {
    final body = await decodeBody(res);
    if (res.statusCode < 200 || res.statusCode >= 300) {
      final message = body is Map ? body['message']?.toString() : null;
      throw ApiException(
        message ?? 'Máy chủ trả về lỗi ${res.statusCode}.',
        statusCode: res.statusCode,
      );
    }
    return body is Map ? body['result'] : body;
  }

  // ---------------------------------------------------------------- Phim

  @override
  Future<List<Movie>> fetchMovies({
    required MovieFilter filter,
    int page = 1,
  }) async {
    final data = await get('movies/filterV2', {
      'limit': _pageSize,
      'page': page,
      // `type` = 1 phim lẻ / 2 phim bộ (xem doc/sources/mamphim.md).
      if (filter.type > 0) 'type': filter.type,
      if (filter.category.id.isNotEmpty) 'genres': filter.category.id,
      if (filter.country.id.isNotEmpty) 'countries': filter.country.id,
      if (filter.year > 0) 'year': filter.year,
      ..._sortParam(filter.sort),
    });
    return _map.movies(_items(data));
  }

  /// Map thứ tự sắp xếp UI sang param nguồn. `sort_by=view` là thứ tự nguồn
  /// hiểu rõ nhất (xem nhiều); `sort` còn lại nguồn coi như khoá lạ -> mặc định.
  Map<String, dynamic> _sortParam(SortOption sort) => switch (sort) {
    SortOption.mostViewed => {'sort_by': 'view'},
    SortOption.newest => {'sort': 'id', 'sort_order': 'desc'},
    SortOption.latest => {'sort_by': 'updated_at'},
  };

  /// Bóc `items` từ object kết quả phân trang `{items, total, ...}`.
  static dynamic _items(dynamic result) =>
      result is Map ? result['items'] : result;

  @override
  Future<List<Movie>> searchMovies(String keyword, {int page = 1}) async {
    final q = keyword.trim();
    if (q.isEmpty) return const [];
    final data = await get('movies/filterV2', {
      'limit': _pageSize,
      'page': page,
      'keyword': q,
    });
    return _map.movies(_items(data));
  }

  @override
  Future<Movie> fetchMovieDetail(String id) async {
    final data = await get('movies/detail/$id', const {});
    return _map.movie(data as JsonMap);
  }

  // --------------------------------------------------------------- Tập

  /// Danh sách tập: `seasons?mId` trả về các season, mỗi season kèm `episodes[]`
  /// (đây là đường công khai duy nhất — `detail` trả `episodes: []` rỗng).
  /// Gom mọi mùa thành một list, xếp theo season → tập.
  @override
  Future<List<Episode>> fetchEpisodes(String movieId) async {
    final data = await get('movies/seasons', {'mId': movieId});
    final seasons = Json.objects(data);
    final episodes = <Episode>[];
    for (final season in seasons) {
      final seasonNumber = Json.integer(season['season_number'], or: 1);
      for (final ep in Json.objects(season['episodes'])) {
        final mapped = _map
            .episode(ep)
            .withMovieId(movieId, season: seasonNumber);
        episodes.add(mapped);
      }
    }
    episodes.sort((a, b) {
      final c = a.season.compareTo(b.season);
      return c != 0 ? c : a.index.compareTo(b.index);
    });
    return episodes;
  }

  /// Link phát: `player/getLink?movie_id` → chuỗi URL embed → `player/embed`
  /// trả **HTML** chứa `const data = {...}`. Bóc JSON nhúng bằng regex rồi lấy
  /// link m3u8. (Không thêm dependency parse HTML — blob JSON là đủ.)
  @override
  Future<Episode> resolveStream(Episode episode) async {
    final movieId = episode.movieId;
    if (movieId.isEmpty) {
      throw const ApiException('Thiếu thông tin phim để lấy link phát.');
    }
    final url = await get('player/getLink', {'movie_id': movieId});
    final html = await getBody(url.toString(), const {});
    final data = _extractEmbedData(html);
    if (data == null) {
      throw const ApiException('Không tìm thấy link phát cho tập này.');
    }
    return (_map as MamphimMapper).episodeWithStream(episode, data);
  }

  /// Bóc object JSON khai báo `const data = {...}` trong trang player embed.
  static Map<String, dynamic>? _extractEmbedData(String html) {
    final marker = 'const data = ';
    final start = html.indexOf(marker);
    if (start < 0) return null;
    final from = start + marker.length;
    // Tìm dấu `}` đóng cân bằng (JSON có object lồng nhau).
    var depth = 0;
    var inStr = false;
    var esc = false;
    for (var i = from; i < html.length; i++) {
      final c = html[i];
      if (inStr) {
        if (esc) {
          esc = false;
        } else if (c == r'\') {
          esc = true;
        } else if (c == '"') {
          inStr = false;
        }
        continue;
      }
      if (c == '"') {
        inStr = true;
      } else if (c == '{') {
        depth++;
      } else if (c == '}') {
        depth--;
        if (depth == 0) {
          try {
            final decoded = jsonDecode(html.substring(from, i + 1));
            return decoded is Map ? JsonMap.from(decoded) : null;
          } on FormatException {
            return null;
          }
        }
      }
    }
    return null;
  }

  // ---------------------------------------------------- Thể loại / quốc gia

  @override
  Future<List<Category>> fetchCategories() async {
    final data = await get('genres/list', const {});
    return _map.categories(data);
  }

  @override
  Future<List<Category>> fetchCountries() async {
    final data = await get('countries/list', const {});
    return _map.categories(data);
  }

  @override
  void dispose() {
    httpClient.close();
  }
}
