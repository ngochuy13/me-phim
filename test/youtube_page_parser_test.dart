import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:me_phim/services/api_types.dart';
import 'package:me_phim/services/sources/youtube/youtube_channels.dart';
import 'package:me_phim/services/sources/youtube/youtube_page_parser.dart';

/// Fixture cắt từ trang tìm kiếm thật trong kênh Não Phẳng Tu Tiên
/// (`/channel/<id>/search?query=Mang Linh Căn Tầm Thường`), 2026-11-26.
void main() {
  const channel = YouTubeChannel(
    'UCZFxno6YgiW4rIJb534B6TQ',
    'Não Phẳng Tu Tiên',
  );
  final now = DateTime.utc(2026, 11, 26, 12);

  test('đọc video trong ytInitialData, ngày đăng tính từ "x trước"', () {
    final html = File(
      'test/fixtures/youtube/channel_search.html',
    ).readAsStringSync();

    final videos = YouTubePageParser.parse(html, channel: channel, now: now);

    expect(videos, hasLength(5));
    final first = videos.first;
    expect(first.id, '89CDxI_m5-E');
    expect(first.title, startsWith('Phần 4-Part 3 (850): Mang Linh Căn'));
    expect(first.channelId, channel.id);
    expect(first.published, now.subtract(const Duration(days: 21)));
  });

  test('tuổi video: tiếng Việt, tiếng Anh, không đọc được', () {
    expect(
      YouTubePageParser.publishedFrom('14 giờ trước', now),
      now.subtract(const Duration(hours: 14)),
    );
    expect(
      YouTubePageParser.publishedFrom('Đã phát trực tiếp 4 tháng trước', now),
      now.subtract(const Duration(days: 120)),
    );
    expect(
      YouTubePageParser.publishedFrom('2 weeks ago', now),
      now.subtract(const Duration(days: 14)),
    );
    expect(YouTubePageParser.publishedFrom('', now), isNull);
  });

  test('trang không có dữ liệu (đổi giao diện / trang chặn) -> lỗi rõ', () {
    expect(
      () =>
          YouTubePageParser.parse('<html></html>', channel: channel, now: now),
      throwsA(isA<ApiException>()),
    );
  });
}
