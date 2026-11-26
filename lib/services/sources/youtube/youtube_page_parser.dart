import 'dart:convert';

import '../../api_types.dart';
import 'youtube_channels.dart';
import 'youtube_feed_parser.dart';
import 'youtube_video.dart';

/// Trang web YouTube (tìm kiếm trong kênh) -> [YouTubeVideo].
///
/// Không có API công khai cho việc này nên đọc `ytInitialData` (JSON nhúng
/// trong HTML). Cấu trúc do YouTube tự đổi, nên chỉ tìm các khối video ở
/// **bất kỳ độ sâu nào** chứ không đi theo đường dẫn cố định: `videoRenderer`
/// (trang tìm kiếm) và `lockupViewModel` (kiểu mới, trang danh sách phát).
/// Trang đổi đến mức không còn khối nào thì trả rỗng, nguồn vẫn chạy bằng RSS.
class YouTubePageParser {
  const YouTubePageParser._();

  static const String _marker = 'var ytInitialData = ';

  /// [now] để đổi "3 tuần trước" thành ngày đăng (gần đúng).
  static List<YouTubeVideo> parse(
    String html, {
    required YouTubeChannel channel,
    required DateTime now,
  }) {
    final data = _initialData(html);
    final out = <YouTubeVideo>[];
    final seen = <String>{};
    void add(String id, String title, String age) {
      if (id.isEmpty || title.isEmpty || !seen.add(id)) return;
      out.add(
        YouTubeVideo(
          id: id,
          title: YouTubeFeedParser.cleanTitle(title, channel.name),
          channelId: channel.id,
          channelName: channel.name,
          published: publishedFrom(age, now),
        ),
      );
    }

    _walk(data, (node) {
      if (node['videoRenderer'] case final Map<String, dynamic> v) {
        add(
          _str(v['videoId']),
          _text(v['title']),
          _text(v['publishedTimeText']),
        );
      }
      if (node['lockupViewModel'] case final Map<String, dynamic> v) {
        if (v['contentType'] != 'LOCKUP_CONTENT_TYPE_VIDEO') return;
        final meta = _path(v, ['metadata', 'lockupMetadataViewModel']);
        add(
          _str(v['contentId']),
          _str(_path(meta, ['title', 'content'])),
          _lockupAge(meta),
        );
      }
    });
    return out;
  }

  static Object? _initialData(String html) {
    final start = html.indexOf(_marker);
    if (start < 0) throw const ApiException('Trang YouTube không có dữ liệu.');
    final from = start + _marker.length;
    final end = html.indexOf(';</script>', from);
    if (end < 0) throw const ApiException('Trang YouTube bị cắt.');
    try {
      return jsonDecode(html.substring(from, end));
    } on FormatException {
      throw const ApiException('Dữ liệu trang YouTube hỏng.');
    }
  }

  static void _walk(Object? node, void Function(Map<String, dynamic>) visit) {
    if (node is Map<String, dynamic>) {
      visit(node);
      for (final v in node.values) {
        _walk(v, visit);
      }
    } else if (node is List) {
      for (final v in node) {
        _walk(v, visit);
      }
    }
  }

  /// "3 tuần trước" / "2 weeks ago" -> [now] trừ đi bấy nhiêu; `null` nếu
  /// không đọc được. Chỉ dùng để xếp phần cùng số, không cần chính xác.
  static DateTime? publishedFrom(String text, DateTime now) {
    final m = _age.firstMatch(text.toLowerCase());
    if (m == null) return null;
    final n = int.parse(m.group(1)!);
    final unit = m.group(2)!;
    final days = switch (unit) {
      'năm' || 'year' => 365 * n,
      'tháng' || 'month' => 30 * n,
      'tuần' || 'week' => 7 * n,
      'ngày' || 'day' => n,
      _ => 0,
    };
    final hours = switch (unit) {
      'giờ' || 'hour' => n,
      _ => 0,
    };
    return now.subtract(Duration(days: days, hours: hours));
  }

  static final RegExp _age = RegExp(
    r'(\d+)\s*(năm|tháng|tuần|ngày|giờ|phút|giây|year|month|week|day|hour|minute|second)',
    unicode: true,
  );

  /// Tuổi video trong `lockupViewModel`: phần chữ có "trước"/"ago" trong
  /// các dòng metadata.
  static String _lockupAge(Object? meta) {
    final rows = _path(meta, [
      'metadata',
      'contentMetadataViewModel',
      'metadataRows',
    ]);
    if (rows is! List) return '';
    for (final row in rows) {
      final parts = _path(row, ['metadataParts']);
      if (parts is! List) continue;
      for (final p in parts) {
        final t = _str(_path(p, ['text', 'content']));
        if (t.contains('trước') || t.contains('ago')) return t;
      }
    }
    return '';
  }

  /// `{simpleText}` hoặc `{runs: [{text}]}`.
  static String _text(Object? node) {
    if (node is! Map) return '';
    if (node['simpleText'] case final String s) return s;
    final runs = node['runs'];
    if (runs is! List) return '';
    return runs.map((r) => r is Map ? _str(r['text']) : '').join();
  }

  static Object? _path(Object? node, List<String> keys) {
    var cur = node;
    for (final k in keys) {
      if (cur is! Map) return null;
      cur = cur[k];
    }
    return cur;
  }

  static String _str(Object? v) => v is String ? v : '';
}
