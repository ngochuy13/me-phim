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
  ),
  build: _build,
);

MovieBackend _build() => YouTubeBackend();

/// Nguồn đọc RSS của nhiều kênh YouTube, gom video thành **bộ phim**.
///
/// Kênh AI đăng mỗi phần một video ("Phần 1", "Tập 13-20"…) nên một thẻ phim
/// = một bộ ([YouTubeSeries]), mỗi phần là một tập. RSS chỉ có 15 video mới
/// nhất mỗi kênh, nên video đã thấy được nhớ lại qua [YouTubeVideoStore] để
/// phần cũ không rơi khỏi bộ.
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

  /// Bộ theo id, video lẻ theo id (bản ghi "Đang xem" cũ khoá theo id video).
  final Map<String, YouTubeSeries> _series = {};
  final Map<String, YouTubeVideo> _videos = {};
  final Map<String, Movie> _oEmbedded = {};
  Future<List<YouTubeSeries>>? _latest;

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
    _latest = null;
    return [for (final s in await _all()) _movie(s)];
  }

  @override
  Future<List<Movie>> searchMovies(String keyword, {int page = 1}) async {
    final key = foldForMatch(keyword);
    if (key.isEmpty || page > 1) return const [];
    return [
      for (final s in await _all())
        if (foldForMatch(
          '${s.first.title.series} ${s.first.video.channelName}',
        ).contains(key))
          _movie(s),
    ];
  }

  @override
  Future<Movie> fetchMovieDetail(String id) async {
    if (await _seriesOf(id) case final s?) return _movie(s);
    if (YouTubeSeries.isSeriesId(id)) throw _gone;
    if (_videos[id] case final v?) return _singleVideo(v);
    return _oEmbed(id);
  }

  @override
  Future<List<Episode>> fetchEpisodes(String movieId) async {
    if (await _seriesOf(movieId) case final s?) {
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
    final part = (await _seriesOf(movieId))?.partAt(index);
    if (part == null) throw _gone;
    return part.video.id;
  }

  /// Bộ theo id (tải danh sách nếu chưa có); `null` nếu [id] không phải bộ
  /// hoặc bộ không còn.
  Future<YouTubeSeries?> _seriesOf(String id) async {
    if (_series[id] case final cached?) return cached;
    try {
      await _all();
    } on ApiException {
      if (YouTubeSeries.isSeriesId(id)) rethrow;
      // Video lẻ: không tải được RSS -> vẫn còn oEmbed.
    }
    return _series[id];
  }

  /// Mọi bộ, mới đăng lên đầu. Nhớ một lượt để tìm kiếm / mở chi tiết ngay
  /// sau đó không tải lại mọi kênh.
  Future<List<YouTubeSeries>> _all() async {
    final pending = _latest ??= _loadAll();
    try {
      return await pending;
    } catch (_) {
      // Lỗi thì lần sau thử lại, đừng nhớ lỗi.
      if (identical(_latest, pending)) _latest = null;
      rethrow;
    }
  }

  Future<List<YouTubeSeries>> _loadAll() async {
    final (perChannel, stored) = await (
      Future.wait(channels.map(_channel)),
      store.loadOrEmpty(),
    ).wait;
    final ok = perChannel.whereType<List<YouTubeVideo>>().toList();
    if (ok.isEmpty) {
      throw const ApiException('Không tải được kênh YouTube nào.');
    }
    final merged = mergeYouTubeVideos(
      stored,
      ok.expand((l) => l),
      channelIds: {for (final c in channels) c.id},
    );
    unawaited(store.saveQuietly(merged));
    final series = YouTubeSeries.group(merged);
    _videos
      ..clear()
      ..addAll({for (final v in merged) v.id: v});
    _series
      ..clear()
      ..addAll({for (final s in series) s.id: s});
    return series;
  }

  /// Một kênh; kênh chết/bị xoá -> `null`, không kéo cả nguồn chết theo.
  Future<List<YouTubeVideo>?> _channel(YouTubeChannel c) async {
    try {
      final xml = await getBody('feeds/videos.xml', {'channel_id': c.id});
      return _parse.parseFeed(xml, channel: c);
    } on ApiException {
      return null;
    }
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
