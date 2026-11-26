import 'dart:isolate';

import 'youtube_channels.dart';
import 'youtube_page_parser.dart';
import 'youtube_series.dart';
import 'youtube_video.dart';

/// Gọi GET và trả thân trả lời — [SourceHttp.getBody] của backend.
typedef YouTubeGet =
    Future<String> Function(String path, Map<String, dynamic> query);

/// Tìm **các phần cũ** của một bộ bằng ô tìm kiếm trong kênh
/// (`/channel/<id>/search?query=<tên bộ>`).
///
/// RSS chỉ có 15 video mới nhất, kênh đăng mỗi ngày nên phần 1–2 trôi mất sau
/// vài ngày. Tìm theo tên bộ trong kênh trả về cả video vài tháng trước; kết
/// quả lẫn bộ khác tên gần giống nên chỉ giữ video có cùng id bộ.
class YouTubeSeriesFinder {
  YouTubeSeriesFinder(this._get, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final YouTubeGet _get;
  final DateTime Function() _clock;

  /// Video của [series] tìm thấy trong [channel] (có thể trùng video đã biết).
  Future<List<YouTubeVideo>> find(
    YouTubeSeries series,
    YouTubeChannel channel,
  ) async {
    final html = await _get('channel/${channel.id}/search', {
      'query': series.first.title.series,
      'hl': 'vi',
    });
    final now = _clock();
    final id = series.id;
    // Trang ~1 MB: đọc JSON ở isolate riêng cho khỏi giật giao diện.
    return Isolate.run(() => _matching(html, channel, now, id));
  }

  static List<YouTubeVideo> _matching(
    String html,
    YouTubeChannel channel,
    DateTime now,
    String seriesId,
  ) => [
    for (final v in YouTubePageParser.parse(html, channel: channel, now: now))
      if (YouTubeSeries.idOf(v) == seriesId) v,
  ];
}
