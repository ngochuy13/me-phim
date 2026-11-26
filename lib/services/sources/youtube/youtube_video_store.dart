import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../app_log.dart';
import 'youtube_video.dart';

/// Kho nhớ video đã thấy qua RSS, giữ lại giữa các phiên.
///
/// RSS chỉ có 15 video mới nhất mỗi kênh. Kênh đăng mỗi ngày nên tuần sau
/// "Phần 1" đã trôi khỏi RSS lúc "Phần 2" vừa ra: không nhớ thì bộ chỉ còn
/// phần 2. Nhớ lại thì bộ đủ dần theo thời gian dùng app — chỉ không lấy lại
/// được video đăng **trước** lần đầu mở nguồn.
abstract interface class YouTubeVideoStore {
  Future<List<YouTubeVideo>> load();
  Future<void> save(List<YouTubeVideo> videos);
}

/// Kho nhớ chỉ là phần thêm: đọc/ghi hỏng thì nguồn vẫn chạy với RSS.
extension QuietYouTubeVideoStore on YouTubeVideoStore {
  Future<List<YouTubeVideo>> loadOrEmpty() async {
    try {
      return await load();
    } catch (e) {
      AppLog.instance.warn('YouTube', 'Không đọc được video đã nhớ: $e');
      return const [];
    }
  }

  Future<void> saveQuietly(List<YouTubeVideo> videos) async {
    try {
      await save(videos);
    } catch (e) {
      AppLog.instance.warn('YouTube', 'Không lưu được video đã nhớ: $e');
    }
  }
}

/// Mỗi kênh giữ tối đa bấy nhiêu video mới nhất (33 kênh × 100 ≈ 3.300
/// video, chừng 1 MB — video tìm thêm trong kênh không có mô tả nên nhẹ).
const int kYouTubeVideosPerChannel = 100;

/// Gộp lượt RSS [fresh] vào [stored]: bản mới thắng (tên/mô tả có thể đã
/// sửa), bỏ video của kênh không còn trong [channelIds], mỗi kênh giữ
/// [perChannel] video mới nhất.
List<YouTubeVideo> mergeYouTubeVideos(
  Iterable<YouTubeVideo> stored,
  Iterable<YouTubeVideo> fresh, {
  required Set<String> channelIds,
  int perChannel = kYouTubeVideosPerChannel,
}) {
  final byId = <String, YouTubeVideo>{
    for (final v in [...stored, ...fresh])
      if (channelIds.contains(v.channelId)) v.id: v,
  };
  final byChannel = <String, List<YouTubeVideo>>{};
  for (final v in byId.values) {
    (byChannel[v.channelId] ??= []).add(v);
  }
  return [
    for (final list in byChannel.values)
      ...(list..sort(
            (a, b) => (b.published ?? DateTime(0)).compareTo(
              a.published ?? DateTime(0),
            ),
          ))
          .take(perChannel),
  ];
}

/// Kho trong SharedPreferences — cùng chỗ với cache trang chủ ([FeedCache]).
class PrefsYouTubeVideoStore implements YouTubeVideoStore {
  const PrefsYouTubeVideoStore();

  static const String _key = 'youtube_videos_v1';

  @override
  Future<List<YouTubeVideo>> load() async {
    final raw = (await SharedPreferences.getInstance()).getString(_key);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return [
        for (final e in decoded)
          if (e is Map) ?YouTubeVideo.fromJson(Map<String, dynamic>.from(e)),
      ];
    } on FormatException {
      return const []; // hỏng -> coi như chưa nhớ gì
    }
  }

  @override
  Future<void> save(List<YouTubeVideo> videos) async {
    final sp = await SharedPreferences.getInstance();
    await sp.setString(_key, jsonEncode([for (final v in videos) v.toJson()]));
  }
}

/// Kho trong bộ nhớ — cho test, hoặc khi không muốn ghi đĩa.
class MemoryYouTubeVideoStore implements YouTubeVideoStore {
  MemoryYouTubeVideoStore([List<YouTubeVideo> initial = const []])
    : videos = [...initial];

  List<YouTubeVideo> videos;

  @override
  Future<List<YouTubeVideo>> load() async => videos;

  @override
  Future<void> save(List<YouTubeVideo> videos) async => this.videos = videos;
}
