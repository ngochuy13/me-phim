import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../../models/category.dart';
import '../../../models/episode.dart';
import '../../../models/movie.dart';
import '../../../utils/vietnamese.dart';
import '../../api_types.dart';
import '../../movie_backend.dart';
import '../../source/movie_source.dart';
import '../../source/source_capabilities.dart';
import '../../source/source_http.dart';
import 'youtube_channels.dart';
import 'youtube_feed_parser.dart';
import 'youtube_catalog.dart';
import 'youtube_series.dart';
import 'youtube_video.dart';
import 'youtube_video_store.dart';

/// Hoạt hình AI thuyết minh/Vietsub từ các kênh YouTube ([kYouTubeAiChannels]).
const MovieSource kYouTubeAiSource = MovieSource(
  id: 'youtube-ai', // ⚠️ KHÔNG đổi sau khi phát hành
  label: 'YouTube AI Vietsub',
  host: 'youtube.com',
  description: 'Hoạt hình AI thuyết minh/Vietsub từ các kênh YouTube',
  capabilities: SourceCapabilities(
    hasSeries: false,
    categoryFilter: false,
    countryFilter: false,
    yearFilter: false,
    sorts: [SortOption.latest],
    dubVi: true,
    subtitleVi: true,
    playback: Playback.youtube,
    episodeKeyById: true,
  ),
  build: _build,
);

MovieBackend _build() => YouTubeBackend();

/// Nguồn YouTube: mỗi thẻ phim là một **bộ** ([YouTubeSeries]), mỗi phần là
/// một tập. Việc tải kênh, nhớ video, tìm phần cũ nằm ở [YouTubeCatalog];
/// lớp này chỉ dịch sang [MovieBackend].
///
/// RSS không phân trang và không có tìm kiếm: trang 1 = mọi bộ theo phần mới
/// đăng, trang sau rỗng; tìm kiếm lọc trong danh sách đó.
class YouTubeBackend extends MovieBackend with SourceHttp {
  YouTubeBackend({
    http.Client? client,
    this.channels = kYouTubeAiChannels,
    this.store = const PrefsYouTubeVideoStore(),
  }) : httpClient = client ?? http.Client();

  final List<YouTubeChannel> channels;
  final YouTubeVideoStore store;
  final YouTubeFeedParser _parse = const YouTubeFeedParser();
  late final YouTubeCatalog _catalog = YouTubeCatalog(
    getBody,
    channels: channels,
    store: store,
  );
  final Map<String, Movie> _oEmbedded = {};

  @override
  final http.Client httpClient;
  @override
  List<String> get baseUrls => const ['https://www.youtube.com'];
  @override
  String get logName => 'YouTube';

  @override
  Map<String, String> headers({required bool auth, required bool json}) =>
      const {'accept-language': 'vi,en;q=0.8'};

  @override
  Future<dynamic> unwrap(http.Response res) async => res.body;

  @override
  Future<List<Movie>> fetchMovies({
    required MovieFilter filter,
    int page = 1,
  }) async {
    if (page > 1) return const [];
    // Kéo lại từ đầu = muốn dữ liệu mới, không dùng bản đã nhớ.
    return [for (final s in await _catalog.latest(refresh: true)) _movie(s)];
  }

  @override
  Future<List<Movie>> searchMovies(String keyword, {int page = 1}) async {
    final key = foldForMatch(keyword);
    if (key.isEmpty || page > 1) return const [];
    return [
      for (final s in await _catalog.latest())
        if (foldForMatch(
          '${s.first.title.series} ${s.first.video.channelName}',
        ).contains(key))
          _movie(s),
    ];
  }

  @override
  Future<Movie> fetchMovieDetail(String id) async {
    if (await _catalog.series(id) case final s?) return _movie(s);
    if (YouTubeSeries.isSeriesId(id)) throw _gone;
    if (_catalog.video(id) case final v?) return _singleVideo(v);
    return _oEmbed(id);
  }

  @override
  Future<List<Episode>> fetchEpisodes(String movieId) async {
    if (await _catalog.series(movieId) case final s?) {
      return s.episodes(YouTubeFeedParser.watchUrl);
    }
    if (YouTubeSeries.isSeriesId(movieId)) throw _gone;
    return [
      Episode(
        id: movieId,
        movieId: movieId,
        season: 1,
        index: 1,
        name: 'Full',
        streamUrl: YouTubeFeedParser.watchUrl(movieId),
      ),
    ];
  }

  /// Tập từ danh sách đã mang id video; tập dựng lại từ "Đang xem" chỉ có
  /// (bộ, số thứ tự phần) -> tra lại bộ.
  @override
  Future<Episode> resolveStream(Episode episode) async {
    final videoId = episode.id.isNotEmpty
        ? episode.id
        : await _videoIdOf(episode.movieId, episode.index);
    return episode.withStream(YouTubeFeedParser.watchUrl(videoId));
  }

  @override
  Future<List<Category>> fetchCategories() async => const [];
  @override
  Future<List<Category>> fetchCountries() async => const [];

  @override
  void dispose() => httpClient.close();

  static const ApiException _gone = ApiException(
    'Bộ này không còn trong danh sách của kênh.',
  );

  Movie _movie(YouTubeSeries s) => s.toMovie(
    poster: YouTubeFeedParser.poster,
    backdrop: YouTubeFeedParser.backdrop,
  );

  /// Video lẻ (id video) dựng thành phim một tập — đường cũ trước khi gom bộ.
  Movie _singleVideo(YouTubeVideo v) => YouTubeSeries.group([v]).single.toMovie(
    poster: YouTubeFeedParser.poster,
    backdrop: YouTubeFeedParser.backdrop,
    id: v.id,
  );

  Future<String> _videoIdOf(String movieId, int index) async {
    if (!YouTubeSeries.isSeriesId(movieId)) return movieId;
    final part = (await _catalog.series(movieId))?.partAt(index);
    if (part == null) throw _gone;
    return part.video.id;
  }

  Future<Movie> _oEmbed(String id) async {
    if (_oEmbedded[id] case final cached?) return cached;
    final body = await getBody('oembed', {
      'url': YouTubeFeedParser.watchUrl(id),
      'format': 'json',
    });
    final Object? json;
    try {
      json = jsonDecode(body);
    } on FormatException {
      throw const ApiException('Video không còn trên YouTube.');
    }
    if (json is! Map<String, dynamic>) {
      throw const ApiException('Video không còn trên YouTube.');
    }
    return _oEmbedded[id] = _parse.fromOEmbed(id, json);
  }
}
