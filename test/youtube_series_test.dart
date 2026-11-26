import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:me_phim/models/episode.dart';
import 'package:me_phim/services/api_types.dart';
import 'package:me_phim/services/sources/youtube/youtube_backend.dart';
import 'package:me_phim/services/sources/youtube/youtube_channels.dart';
import 'package:me_phim/services/sources/youtube/youtube_video.dart';
import 'package:me_phim/services/sources/youtube/youtube_video_store.dart';
import 'package:me_phim/theme/app_theme.dart';
import 'package:me_phim/widgets/youtube_parts_list.dart';

const _channel = YouTubeChannel('UC_ga', 'Gà Vàng');

/// Một video RSS: (id, tên, ngày đăng 11/2026, có phải Shorts).
typedef _Entry = (String id, String title, int day, {bool short});

/// RSS Atom tối thiểu đủ cho parser.
String _feed(List<_Entry> entries) {
  final items = entries.map((e) {
    final (id, title, day, :short) = e;
    final link = short
        ? 'https://www.youtube.com/shorts/$id'
        : 'https://www.youtube.com/watch?v=$id';
    return '''
<entry>
  <yt:videoId>$id</yt:videoId>
  <title>$title | Gà Vàng</title>
  <link rel="alternate" href="$link"/>
  <published>2026-11-${day.toString().padLeft(2, '0')}T10:00:00+00:00</published>
  <media:group><media:description>Mô tả $id</media:description></media:group>
</entry>''';
  }).join();
  return '<?xml version="1.0" encoding="UTF-8"?>'
      '<feed xmlns:yt="http://www.youtube.com/xml/schemas/2015" '
      'xmlns:media="http://search.yahoo.com/mrss/" '
      'xmlns="http://www.w3.org/2005/Atom">$items</feed>';
}

http.Response _utf8(String body, {int status = 200}) => http.Response.bytes(
  utf8.encode(body),
  status,
  headers: {'content-type': 'text/html; charset=utf-8'},
);

/// Trang tìm kiếm trong kênh tối thiểu: (id, tên, "x trước").
String _searchPage(List<(String, String, String)> videos) {
  final items = [
    for (final (id, title, age) in videos)
      {
        'videoRenderer': {
          'videoId': id,
          'title': {
            'runs': [
              {'text': title},
            ],
          },
          'publishedTimeText': {'simpleText': age},
        },
      },
  ];
  return '<script>var ytInitialData = '
      '${jsonEncode({'contents': items})};</script>';
}

/// [search] trả trang tìm kiếm trong kênh; `null` = 500.
YouTubeBackend _backend(
  String feed,
  YouTubeVideoStore store, {
  String? search,
  List<Uri>? calls,
}) => YouTubeBackend(
  channels: const [_channel],
  store: store,
  client: MockClient((req) async {
    calls?.add(req.url);
    if (!req.url.path.endsWith('/search')) return _utf8(feed);
    return search == null ? _utf8('', status: 500) : _utf8(search);
  }),
);

void main() {
  final feed = _feed([
    ('p2', 'PHẦN 2 | TÀ MÔN ĐỆ TỬ', 20, short: false),
    ('other', 'Full | Thợ Săn Thập Niên 80', 18, short: false),
    ('p1', 'PHẦN 1 | Tà Môn Đệ Tử', 10, short: false),
    ('promo', 'Phim mới: [Tà Môn Đệ Tử]. Xem ngay nhé!', 21, short: true),
  ]);

  test('các phần cùng tên gom thành một bộ, xếp theo số phần', () async {
    final backend = _backend(feed, MemoryYouTubeVideoStore());
    addTearDown(backend.dispose);

    final movies = await backend.fetchMovies(filter: const MovieFilter());
    expect(movies.map((m) => m.title), [
      // Tên theo phần 1; phần 2 đăng 20/11 (mới nhất) đưa cả bộ lên đầu.
      'Tà Môn Đệ Tử',
      'Thợ Săn Thập Niên 80',
    ], reason: 'Shorts quảng cáo bị bỏ');

    final series = movies.first;
    expect(series.type, 2);
    expect(series.episodeTotal, 2);
    expect(series.poster, contains('/p1/'), reason: 'ảnh của phần đầu');

    final parts = await backend.fetchEpisodes(series.id);
    expect(parts.map((e) => (e.index, e.name, e.id)), [
      (1, 'Phần 1', 'p1'),
      (2, 'Phần 2', 'p2'),
    ]);
  });

  test('"Đang xem" chỉ nhớ (bộ, số phần) -> tra ra đúng video', () async {
    final backend = _backend(feed, MemoryYouTubeVideoStore());
    addTearDown(backend.dispose);
    final [series, ...] = await backend.fetchMovies(
      filter: const MovieFilter(),
    );

    final resumed = await backend.resolveStream(
      Episode(movieId: series.id, season: 1, index: 2, name: ''),
    );
    expect(resumed.streamUrl, 'https://www.youtube.com/watch?v=p2');

    await expectLater(
      backend.resolveStream(
        Episode(movieId: series.id, season: 1, index: 9, name: ''),
      ),
      throwsA(isA<ApiException>()),
    );
  });

  test('phần đã trôi khỏi RSS vẫn còn trong bộ nhờ kho nhớ', () async {
    final store = MemoryYouTubeVideoStore();
    final first = _backend(feed, store);
    await first.fetchMovies(filter: const MovieFilter());
    first.dispose();
    await pumpEventQueue(); // lượt ghi kho chạy nền

    // Tuần sau: RSS chỉ còn phần 2 và phần 3 mới ra.
    final later = _backend(
      _feed([
        ('p3', 'PHẦN 3 | Tà Môn Đệ Tử', 27, short: false),
        ('p2', 'PHẦN 2 | TÀ MÔN ĐỆ TỬ', 20, short: false),
      ]),
      store,
    );
    addTearDown(later.dispose);
    final [series, ...] = await later.fetchMovies(filter: const MovieFilter());

    final parts = await later.fetchEpisodes(series.id);
    expect(parts.map((e) => e.id), ['p1', 'p2', 'p3']);
  });

  group('tìm phần cũ trong kênh', () {
    final rss = _feed([
      ('p3', 'PHẦN 3 | Tà Môn Đệ Tử', 25, short: false),
      ('p2', 'PHẦN 2 | Tà Môn Đệ Tử', 20, short: false),
    ]);
    final search = _searchPage([
      ('p1', 'PHẦN 1 | Tà Môn Đệ Tử | Gà Vàng', '1 tháng trước'),
      ('p2', 'PHẦN 2 | Tà Môn Đệ Tử | Gà Vàng', '6 ngày trước'),
      ('khac', 'PHẦN 1 | Tà Môn Đệ Tử Khác', '2 tuần trước'),
    ]);

    test(
      'mở bộ -> tìm tên bộ trong kênh, thêm phần đã trôi khỏi RSS',
      () async {
        final calls = <Uri>[];
        final store = MemoryYouTubeVideoStore();
        final backend = _backend(rss, store, search: search, calls: calls);
        addTearDown(backend.dispose);
        final [series] = await backend.fetchMovies(filter: const MovieFilter());

        final parts = await backend.fetchEpisodes(series.id);
        expect(parts.map((e) => e.id), [
          'p1',
          'p2',
          'p3',
        ], reason: 'bộ khác tên gần giống bị bỏ');
        final query = calls.last;
        expect(query.path, '/channel/UC_ga/search');
        expect(query.queryParameters['query'], 'Tà Môn Đệ Tử');

        await backend.fetchMovieDetail(series.id);
        await backend.fetchMovies(filter: const MovieFilter()); // làm mới RSS
        expect((await backend.fetchEpisodes(series.id)).map((e) => e.id), [
          'p1',
          'p2',
          'p3',
        ], reason: 'làm mới RSS không làm mất phần đã tìm');
        expect(
          calls.where((u) => u.path.endsWith('/search')),
          hasLength(1),
          reason: 'mỗi bộ tìm một lần mỗi phiên',
        );
        await pumpEventQueue();
        expect(
          store.videos.map((v) => v.id),
          contains('p1'),
          reason: 'phần tìm được cũng vào kho nhớ',
        );
      },
    );

    test('tìm lỗi -> vẫn có các phần đã biết, lần sau thử lại', () async {
      final calls = <Uri>[];
      final backend = _backend(rss, MemoryYouTubeVideoStore(), calls: calls);
      addTearDown(backend.dispose);
      final [series] = await backend.fetchMovies(filter: const MovieFilter());

      expect((await backend.fetchEpisodes(series.id)).map((e) => e.id), [
        'p2',
        'p3',
      ]);
      await backend.fetchEpisodes(series.id);
      expect(calls.where((u) => u.path.endsWith('/search')), hasLength(2));
    });
  });

  test('kho nhớ: bỏ kênh đã gỡ, mỗi kênh giữ video mới nhất', () {
    YouTubeVideo v(String id, String channel, int day) => YouTubeVideo(
      id: id,
      title: id,
      channelId: channel,
      channelName: channel,
      published: DateTime.utc(2026, 11, day),
    );
    final merged = mergeYouTubeVideos(
      [v('old', 'A', 1), v('mid', 'A', 5), v('gone', 'B', 9)],
      [v('new', 'A', 9), v('mid', 'A', 5)],
      channelIds: {'A'},
      perChannel: 2,
    );
    expect(merged.map((e) => e.id), ['new', 'mid']);
  });

  test('bộ không còn -> báo lỗi rõ ràng', () async {
    final backend = _backend(feed, MemoryYouTubeVideoStore());
    addTearDown(backend.dispose);
    await expectLater(
      backend.fetchEpisodes('UC_ga~khong-co'),
      throwsA(isA<ApiException>()),
    );
  });

  testWidgets(
    'danh sách phần: nút "Phần sau" mở phần kế, dựng ở cỡ điện thoại',
    (tester) async {
      tester.view
        ..physicalSize = const Size(390, 844)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      const parts = [
        Episode(id: 'p1', movieId: 's', season: 1, index: 1, name: 'Phần 1'),
        Episode(id: 'p2', movieId: 's', season: 1, index: 2, name: 'Phần 2'),
      ];
      Episode? picked;

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: ListView(
              children: [
                YouTubePartsList(
                  parts: parts,
                  current: parts.first,
                  onSelect: (e) => picked = e,
                ),
              ],
            ),
          ),
        ),
      );

      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Phần sau · Phần 2'));
      expect(picked?.id, 'p2');
    },
  );
}
