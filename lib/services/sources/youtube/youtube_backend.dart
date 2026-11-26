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

/// Nguồn đọc RSS của nhiều kênh YouTube, gộp thành một danh sách phim.
///
/// RSS không phân trang (mỗi kênh 15 video mới nhất) và không có tìm kiếm, nên:
/// trang 1 = mọi kênh gộp lại theo ngày đăng, trang sau rỗng; tìm kiếm lọc
/// trong danh sách đó. Phim đã tải được giữ trong bộ nhớ để mở chi tiết không
/// phải gọi lại; video đã trôi khỏi RSS thì hỏi oEmbed.
class YouTubeBackend extends MovieBackend with SourceHttp {
  YouTubeBackend({http.Client? client, this.channels = kYouTubeAiChannels})
    : httpClient = client ?? http.Client();

  final List<YouTubeChannel> channels;
  final YouTubeFeedParser _parse = const YouTubeFeedParser();
  final Map<String, Movie> _known = {};
  Future<List<Movie>>? _latest;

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
    return _all();
  }

  @override
  Future<List<Movie>> searchMovies(String keyword, {int page = 1}) async {
    final key = foldForMatch(keyword);
    if (key.isEmpty || page > 1) return const [];
    final all = await _all();
    return [
      for (final m in all)
        if (foldForMatch('${m.title} ${m.lang}').contains(key)) m,
    ];
  }

  @override
  Future<Movie> fetchMovieDetail(String id) async {
    if (_known[id] case final cached?) return cached;
    try {
      await _all();
    } on ApiException {
      // Không tải được RSS -> vẫn còn oEmbed.
    }
    return _known[id] ?? await _oEmbed(id);
  }

  @override
  Future<List<Episode>> fetchEpisodes(String movieId) async => [
    Episode(
      id: movieId,
      movieId: movieId,
      season: 1,
      index: 1,
      name: 'Full',
      streamUrl: YouTubeFeedParser.watchUrl(movieId),
    ),
  ];

  /// Tập lưu ở tab "Đang xem" không mang link — dựng lại từ id video.
  @override
  Future<Episode> resolveStream(Episode episode) async =>
      episode.withStream(YouTubeFeedParser.watchUrl(episode.movieId));

  @override
  Future<List<Category>> fetchCategories() async => const [];
  @override
  Future<List<Category>> fetchCountries() async => const [];

  @override
  void dispose() => httpClient.close();

  /// Mọi kênh, mới đăng lên đầu. Nhớ một lượt để tìm kiếm / mở chi tiết ngay
  /// sau đó không tải lại 8 kênh.
  Future<List<Movie>> _all() async {
    final pending = _latest ??= _loadAll();
    try {
      return await pending;
    } catch (_) {
      // Lỗi thì lần sau thử lại, đừng nhớ lỗi.
      if (identical(_latest, pending)) _latest = null;
      rethrow;
    }
  }

  Future<List<Movie>> _loadAll() async {
    final perChannel = await Future.wait(channels.map(_channel));
    final ok = perChannel.whereType<List<Movie>>().toList();
    if (ok.isEmpty) {
      throw const ApiException('Không tải được kênh YouTube nào.');
    }
    final all = ok.expand((l) => l).toList()
      ..sort(
        (a, b) =>
            (b.updatedAt ?? DateTime(0)).compareTo(a.updatedAt ?? DateTime(0)),
      );
    for (final m in all) {
      _known[m.id] = m;
    }
    return all;
  }

  /// Một kênh; kênh chết/bị xoá -> `null`, không kéo cả nguồn chết theo.
  Future<List<Movie>?> _channel(YouTubeChannel c) async {
    try {
      final xml = await getBody('feeds/videos.xml', {'channel_id': c.id});
      return _parse.parseFeed(xml, channelName: c.name);
    } on ApiException {
      return null;
    }
  }

  Future<Movie> _oEmbed(String id) async {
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
    return _known[id] = _parse.fromOEmbed(id, json);
  }
}
