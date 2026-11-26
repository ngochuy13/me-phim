import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart';

import '../models/episode.dart';
import '../models/movie.dart';
import '../services/movie_api.dart';
import '../services/prefs.dart';
import '../services/sources/youtube/youtube_feed_parser.dart';
import '../services/watch_recorder.dart';
import '../theme/tokens.dart';
import '../widgets/status_views.dart';

/// Màn phát cho nguồn [Playback.youtube]: trình phát nhúng chính chủ của
/// YouTube (iframe trong WebView), không bóc link video.
///
/// Ghi tiến độ y như màn phát m3u8 (qua [WatchRecorder]) để phim YouTube cũng
/// lên tab "Đang xem" và mở lại đúng chỗ dở.
class YouTubePlayerPage extends StatefulWidget {
  const YouTubePlayerPage({
    super.key,
    required this.api,
    required this.prefs,
    required this.movie,
    required this.episode,
    this.startFromBeginning = false,
  });

  final MovieApi api;
  final Prefs prefs;
  final Movie movie;
  final Episode episode;
  final bool startFromBeginning;

  @override
  State<YouTubePlayerPage> createState() => _YouTubePlayerPageState();
}

class _YouTubePlayerPageState extends State<YouTubePlayerPage> {
  static const Duration _saveInterval = Duration(seconds: 5);

  late final WatchRecorder _recorder = WatchRecorder(
    prefs: widget.prefs,
    source: widget.api.source,
    movie: widget.movie,
  );

  late final YoutubePlayerController _controller =
      YoutubePlayerController.fromVideoId(
        videoId: widget.episode.movieId,
        autoPlay: true,
        startSeconds: _resumeAt(),
        params: const YoutubePlayerParams(
          showFullscreenButton: true,
          strictRelatedVideos: true,
          interfaceLanguage: 'vi',
          captionLanguage: 'vi',
        ),
      );

  Duration _position = Duration.zero;
  Duration _total = Duration.zero;
  StreamSubscription<YoutubeVideoState>? _stateSub;
  Timer? _saveTimer;

  @override
  void initState() {
    super.initState();
    _stateSub = _controller.videoStateStream.listen(
      (s) => _position = s.position,
    );
    _saveTimer = Timer.periodic(_saveInterval, (_) => _save());
  }

  /// Giây bắt đầu: chỗ dở đã lưu, trừ khi người dùng chọn "Xem từ đầu".
  double? _resumeAt() {
    if (widget.startFromBeginning) return null;
    final ms = _recorder.savedPositionMs(widget.episode);
    return ms > 0 ? ms / 1000 : null;
  }

  void _save() {
    _total = _controller.value.metaData.duration;
    if (_position.inSeconds < 3 || _total == Duration.zero) return;
    _recorder.save(widget.episode, position: _position, total: _total);
  }

  @override
  void dispose() {
    _saveTimer?.cancel();
    _save(); // ghi lần cuối trước khi thoát
    _stateSub?.cancel();
    _controller.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.movie.title, maxLines: 1)),
      body: ListView(
        children: [
          _playerOrError(YoutubePlayer(controller: _controller)),
          _VideoInfo(movie: widget.movie),
        ],
      ),
    );
  }

  /// Chủ kênh chặn nhúng / video bị gỡ -> nói rõ + lối mở bằng app YouTube.
  Widget _playerOrError(Widget player) => YoutubeValueBuilder(
    controller: _controller,
    builder: (context, value) {
      if (value.error == YoutubeError.none) return player;
      return EmptyView(
        icon: Icons.ondemand_video_outlined,
        message: _errorText(value.error),
        action: FilledButton.icon(
          onPressed: _openInYouTube,
          icon: const Icon(Icons.open_in_new_rounded),
          label: const Text('Mở trên YouTube'),
        ),
      );
    },
  );

  static String _errorText(YoutubeError e) => switch (e) {
    YoutubeError.notEmbeddable || YoutubeError.sameAsNotEmbeddable =>
      'Chủ kênh không cho phát video này ngoài YouTube.',
    YoutubeError.videoNotFound ||
    YoutubeError.cannotFindVideo => 'Video đã bị gỡ khỏi YouTube.',
    _ => 'Không phát được video này.',
  };

  Future<void> _openInYouTube() => launchUrl(
    Uri.parse(YouTubeFeedParser.watchUrl(widget.episode.movieId)),
    mode: LaunchMode.externalApplication,
  );
}

/// Tên, kênh, mô tả dưới trình phát.
class _VideoInfo extends StatelessWidget {
  const _VideoInfo({required this.movie});

  final Movie movie;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final outline = Theme.of(context).colorScheme.outline;
    return Padding(
      padding: const EdgeInsets.all(AppSpace.loose),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: AppSpace.normal,
        children: [
          Text(movie.title, style: text.titleMedium),
          if (movie.lang.isNotEmpty)
            Text(movie.lang, style: text.bodySmall?.copyWith(color: outline)),
          if (movie.description.isNotEmpty)
            Text(movie.description, style: text.bodyMedium),
        ],
      ),
    );
  }
}
