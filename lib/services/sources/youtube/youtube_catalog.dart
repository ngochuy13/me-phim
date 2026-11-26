import 'dart:async';

import '../../api_types.dart';
import '../../app_log.dart';
import 'youtube_channels.dart';
import 'youtube_feed_parser.dart';
import 'youtube_series.dart';
import 'youtube_series_finder.dart';
import 'youtube_video.dart';
import 'youtube_video_store.dart';

/// Danh sách bộ của mọi kênh, giữ trong bộ nhớ một phiên.
///
/// Nguồn video có ba lớp, gom lại rồi mới chia bộ:
/// 1. RSS kênh — 15 video mới nhất, tải lại mỗi lần làm mới trang chủ;
/// 2. kho nhớ ([YouTubeVideoStore]) — video đã thấy ở các lần trước;
/// 3. tìm trong kênh ([YouTubeSeriesFinder]) — phần cũ của bộ đang mở.
class YouTubeCatalog {
  YouTubeCatalog(YouTubeGet get, {required this.channels, required this.store})
    : _get = get,
      _finder = YouTubeSeriesFinder(get);

  final List<YouTubeChannel> channels;
  final YouTubeVideoStore store;
  final YouTubeGet _get;
  final YouTubeSeriesFinder _finder;
  final YouTubeFeedParser _parse = const YouTubeFeedParser();
  late final Set<String> _channelIds = {for (final c in channels) c.id};

  /// Bộ theo id, video theo id (bản ghi "Đang xem" cũ khoá theo id video).
  final Map<String, YouTubeSeries> _series = {};
  final Map<String, YouTubeVideo> _videos = {};

  /// Video tìm thêm trong kênh — giữ riêng để lượt tải lại RSS không làm mất,
  /// kể cả khi kho nhớ đã cắt bớt chúng.
  final Map<String, YouTubeVideo> _found = {};

  /// Mỗi bộ chỉ tìm phần cũ một lần mỗi phiên (thất bại thì lần sau thử lại).
  final Map<String, Future<void>> _searched = {};
  Future<List<YouTubeSeries>>? _latest;

  /// Mọi bộ, phần mới đăng gần nhất lên đầu. [refresh] = tải lại RSS.
  Future<List<YouTubeSeries>> latest({bool refresh = false}) {
    if (refresh) _latest = null;
    return _all();
  }

  /// Video đã biết theo id, `null` nếu chưa thấy.
  YouTubeVideo? video(String id) => _videos[id];

  /// Bộ theo id, đã tìm thêm phần cũ trong kênh; `null` nếu [id] không phải
  /// bộ hoặc bộ không còn.
  ///
  /// Mọi đường lấy tập (trang chi tiết, "Đang xem") đều qua đây, nên số thứ
  /// tự phần luôn tính trên cùng một danh sách đầy đủ.
  Future<YouTubeSeries?> series(String id) async {
    if (!_series.containsKey(id)) {
      try {
        await _all();
      } on ApiException {
        if (YouTubeSeries.isSeriesId(id)) rethrow;
        // Video lẻ: không tải được RSS -> vẫn còn oEmbed.
      }
    }
    final series = _series[id];
    if (series == null) return null;
    await (_searched[id] ??= _searchOlder(series));
    return _series[id];
  }

  /// Tìm phần cũ của [s] trong kênh rồi gom lại. Lỗi chỉ ghi log: bộ vẫn
  /// dùng được với các phần đã có.
  Future<void> _searchOlder(YouTubeSeries s) async {
    final channelId = s.first.video.channelId;
    final channel = channels.where((c) => c.id == channelId).firstOrNull;
    if (channel == null) return;
    try {
      final found = await _finder.find(s, channel);
      final fresh = [
        for (final v in found)
          if (!_videos.containsKey(v.id)) v,
      ];
      if (fresh.isEmpty) return;
      _found.addAll({for (final v in fresh) v.id: v});
      _rebuild(_videos.values.toList());
      unawaited(
        store.saveQuietly(
          mergeYouTubeVideos(const [], _videos.values, channelIds: _channelIds),
        ),
      );
    } on ApiException catch (e) {
      _searched.remove(s.id);
      AppLog.instance.warn(
        'YouTube',
        'Không tìm được phần cũ của "${s.first.title.series}": ${e.message}',
      );
    }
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
      channelIds: _channelIds,
    );
    unawaited(store.saveQuietly(merged));
    return _rebuild(merged);
  }

  /// Gom lại mọi bộ từ [videos] + video đã tìm thêm.
  List<YouTubeSeries> _rebuild(List<YouTubeVideo> videos) {
    _videos
      ..clear()
      ..addAll({for (final v in videos) v.id: v})
      ..addAll(_found);
    final series = YouTubeSeries.group(_videos.values);
    _series
      ..clear()
      ..addAll({for (final s in series) s.id: s});
    return series;
  }

  /// Một kênh; kênh chết/bị xoá -> `null`, không kéo cả nguồn chết theo.
  Future<List<YouTubeVideo>?> _channel(YouTubeChannel c) async {
    try {
      final xml = await _get('feeds/videos.xml', {'channel_id': c.id});
      return _parse.parseFeed(xml, channel: c);
    } on ApiException {
      return null;
    }
  }
}
