import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:me_phim/models/episode.dart';
import 'package:me_phim/services/api_types.dart';
import 'package:me_phim/services/source/source_capabilities.dart';
import 'package:me_phim/services/sources/youtube/youtube_backend.dart';
import 'package:me_phim/services/sources/youtube/youtube_channels.dart';
import 'package:me_phim/services/sources/youtube/youtube_feed_parser.dart';
import 'package:me_phim/services/sources/youtube/youtube_video_store.dart';

/// Fixture cắt từ RSS thật 2026-11-26, mỗi kênh giữ 2 video.
String _fixture(String name) =>
    File('test/fixtures/youtube/$name.xml').readAsStringSync();

const _daudau = YouTubeChannel('UC_daudau', 'Đậu Đậu Vietsub');
const _gavang = YouTubeChannel('UC_gavang', 'Gà Vàng');
const _dead = YouTubeChannel('UC_dead', 'Kênh Bị Xoá');

http.Response _ok(String body, {String type = 'application/xml'}) =>
    http.Response.bytes(
      utf8.encode(body),
      200,
      headers: {'content-type': '$type; charset=utf-8'},
    );

/// Backend với 3 kênh: 2 kênh sống (fixture) + 1 kênh bị xoá (404 HTML).
YouTubeBackend _backend(List<Uri> calls, {YouTubeVideoStore? store}) =>
    YouTubeBackend(
      channels: const [_daudau, _gavang, _dead],
      store: store ?? MemoryYouTubeVideoStore(),
      client: MockClient((req) async {
        calls.add(req.url);
        if (req.url.path.endsWith('/oembed')) {
          return _ok(
            '{"title":"Video Cũ | Gà Vàng","author_name":"Gà Vàng"}',
            type: 'application/json',
          );
        }
        return switch (req.url.queryParameters['channel_id']) {
          'UC_daudau' => _ok(_fixture('daudau')),
          'UC_gavang' => _ok(_fixture('gavang')),
          _ => http.Response('<html>404</html>', 404),
        };
      }),
    );

void main() {
  final calls = <Uri>[];
  late YouTubeBackend backend;
  setUp(() {
    calls.clear();
    backend = _backend(calls);
  });
  tearDown(() => backend.dispose());

  test('trang 1: gộp mọi kênh mới đăng lên đầu, kênh chết bị bỏ qua', () async {
    final movies = await backend.fetchMovies(filter: const MovieFilter());

    expect(movies.map((m) => m.slug), [
      'KNvfEhwpXe8', // Đậu Đậu 26/11 02:00
      'GvHY2T07jE0', // Gà Vàng 25/11 13:04
      'JLBpETfytlo', // Đậu Đậu 25/11 13:00
      'mka1cBv_RRA', // Gà Vàng 25/11 12:01
    ]);
    expect(movies.first.id, startsWith('UC_daudau~'), reason: 'id bộ');
    expect(calls.where((u) => u.path == '/feeds/videos.xml'), hasLength(3));
    expect(
      await backend.fetchMovies(filter: const MovieFilter(), page: 2),
      isEmpty,
      reason: 'RSS không phân trang',
    );
  });

  test('bộ một phần -> phim lẻ, tên bỏ đuôi tên kênh', () async {
    final [first, ...] = await backend.fetchMovies(filter: const MovieFilter());

    expect(
      first.title,
      'Sinh Tồn Tầng Lầu Từ Bới Rác Thành Bá Chủ Vạch Trần '
      'Âm Mưu Đứng Sau Hệ Thống',
    );
    expect(first.type, 1);
    expect(first.lang, 'Đậu Đậu Vietsub');
    expect(first.poster, 'https://i.ytimg.com/vi/KNvfEhwpXe8/hq720.jpg');
    expect(first.updatedAt, DateTime.utc(2026, 11, 26, 2, 0, 26));
    expect(first.description, isNotEmpty);
  });

  test('đuôi không phải tên kênh thì giữ nguyên', () {
    expect(
      YouTubeFeedParser.cleanTitle('Bảo Bối | Full Version', 'Sora Dub'),
      'Bảo Bối | Full Version',
    );
    expect(
      YouTubeFeedParser.cleanTitle('Bảo Bối l Sora Dub', 'Sora Dub'),
      'Bảo Bối',
    );
    expect(
      YouTubeFeedParser.cleanTitle('Nàng Thiên Nga | Sumio', 'Su Mio'),
      'Nàng Thiên Nga',
      reason: 'kênh ký tên không dấu cách',
    );
  });

  test('tìm kiếm lọc tại chỗ, không tải lại kênh', () async {
    final found = await backend.searchMovies('zombie');
    final again = await backend.searchMovies('gà vàng');

    expect(found.map((m) => m.slug), ['JLBpETfytlo']);
    expect(again, hasLength(2), reason: 'tìm theo tên kênh');
    expect(calls, hasLength(3), reason: 'lượt 2 dùng danh sách đã nhớ');
  });

  test(
    'chi tiết: video trong RSS lấy từ bộ nhớ, video cũ hỏi oEmbed',
    () async {
      final known = await backend.fetchMovieDetail('GvHY2T07jE0');
      expect(known.id, 'GvHY2T07jE0', reason: 'bản ghi cũ giữ id video');
      final old = await backend.fetchMovieDetail('oldVideo123');

      expect(known.lang, 'Gà Vàng');
      expect(old.title, 'Video Cũ');
      expect(
        calls.last.queryParameters['url'],
        'https://www.youtube.com/watch?v=oldVideo123',
      );
    },
  );

  test('id video cũ: một tập "Full", dựng lại link từ id', () async {
    final [ep] = await backend.fetchEpisodes('GvHY2T07jE0');
    final resumed = await backend.resolveStream(
      const Episode(movieId: 'GvHY2T07jE0', season: 1, index: 1, name: ''),
    );

    expect(ep.streamUrl, 'https://www.youtube.com/watch?v=GvHY2T07jE0');
    expect(resumed.streamUrl, ep.streamUrl);
  });

  test('mọi kênh chết -> báo lỗi, lần sau thử lại chứ không nhớ lỗi', () async {
    var hits = 0;
    final dead = YouTubeBackend(
      channels: const [_dead],
      store: MemoryYouTubeVideoStore(),
      client: MockClient((_) async {
        hits++;
        return http.Response('', 404);
      }),
    );
    addTearDown(dead.dispose);

    await expectLater(dead.searchMovies('x'), throwsA(isA<ApiException>()));
    await expectLater(dead.searchMovies('x'), throwsA(isA<ApiException>()));
    expect(hits, 2);
  });

  test('nguồn khai phát bằng YouTube', () {
    expect(kYouTubeAiSource.capabilities.playback, Playback.youtube);
    expect(kYouTubeAiSource.capabilities.streams, isTrue);
  });
}
