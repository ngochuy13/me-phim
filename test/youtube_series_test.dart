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

YouTubeBackend _backend(String feed, YouTubeVideoStore store) => YouTubeBackend(
  channels: const [_channel],
  store: store,
  client: MockClient(
    (_) async => http.Response.bytes(
      utf8.encode(feed),
      200,
      headers: {'content-type': 'application/xml; charset=utf-8'},
    ),
  ),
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
