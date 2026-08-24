import 'dart:async';

import 'package:chewie/chewie.dart';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../models/episode.dart';
import '../models/movie.dart';
import '../models/watch.dart';
import '../services/app_log.dart';
import '../services/movie_api.dart';
import '../services/prefs.dart';
import '../widgets/status_views.dart';

/// Màn phát video với `video_player` + `chewie`. Mamphim trả link **m3u8** trực
/// tiếp (không phải embed) nên dùng player native là được — không cần webview.
///
/// Lưu vị trí xem: mỗi ~5s và lúc thoát (`dispose`) ghi qua [WatchProgressStore]
/// (vị trí mịn để seek lại) và [LocalWatchingStore] (bản tĩnh để render thẻ
/// "Đang xem"). Mở lại tập dở thì seek đúng chỗ cũ.
class PlayerPage extends StatefulWidget {
  final MovieApi api;
  final Prefs prefs;
  final Movie movie;
  final Episode episode;
  const PlayerPage({
    super.key,
    required this.api,
    required this.prefs,
    required this.movie,
    required this.episode,
  });

  @override
  State<PlayerPage> createState() => _PlayerPageState();
}

class _PlayerPageState extends State<PlayerPage> {
  VideoPlayerController? _video;
  ChewieController? _chewie;
  bool _loading = true;
  Object? _error;

  static const Duration _saveInterval = Duration(seconds: 5);
  Timer? _saveTimer;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      // Bước 1: hỏi nguồn link phát thật cho tập này.
      final resolved = await widget.api.resolveStream(widget.episode);
      final url = resolved.streamUrl;
      if (url == null || url.isEmpty) {
        throw const ApiException('Nguồn không trả link phát cho tập này.');
      }
      AppLog.instance.success(
        'Player',
        'Lấy link phát "${widget.episode.label}": ${url.split('/').last}',
      );
      if (!mounted) return;
      // Bước 2: mở video.
      final video = VideoPlayerController.networkUrl(Uri.parse(url));
      await video.initialize();
      if (!mounted) {
        video.dispose();
        return;
      }
      final chewie = ChewieController(
        videoPlayerController: video,
        autoPlay: true,
        allowMuting: true,
        allowPlaybackSpeedChanging: true,
        aspectRatio: video.value.aspectRatio,
      );
      setState(() {
        _video = video;
        _chewie = chewie;
        _loading = false;
      });
      _restoreProgress();
      _startSaving();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e;
      });
    }
  }

  /// Mở lại tập đang dở -> seek đúng chỗ cũ (nếu tập khớp và có vị trí lưu).
  void _restoreProgress() {
    final spot = widget.prefs.watchProgress.spot(
      widget.api.source,
      movieId: widget.movie.id,
      season: widget.episode.season,
      episodeIndex: widget.episode.index,
    );
    final pos = spot?.positionMs ?? 0;
    final controller = _video;
    if (pos > 0 && controller != null && controller.value.isInitialized) {
      // Chỉ seek nếu chưa xem gần hết — tránh jump về cuối phim.
      final durMs = controller.value.duration.inMilliseconds;
      if (durMs <= 0 || pos < durMs - 15000) {
        controller.seekTo(Duration(milliseconds: pos));
      }
    }
  }

  void _startSaving() {
    _saveTimer = Timer.periodic(_saveInterval, (_) => _saveProgress());
  }

  /// Ghi tiến độ hiện tại — lẫn vị trí mịn lẫn bản tĩnh cho tab "Đang xem".
  void _saveProgress() {
    final controller = _video;
    if (controller == null || !controller.value.isInitialized) return;
    final pos = controller.value.position.inMilliseconds;
    final dur = controller.value.duration.inMilliseconds;
    if (pos > 0 && dur > 0) {
      AppLog.instance.info(
        'Tiến độ',
        '${widget.movie.title} · ${widget.episode.label}: '
            '$pos ms / $dur ms',
      );
    }
    widget.prefs.watchProgress.save(
      widget.api.source,
      movieId: widget.movie.id,
      season: widget.episode.season,
      episodeIndex: widget.episode.index,
      positionMs: pos,
      durationMs: dur,
    );
    final movie = widget.movie;
    widget.prefs.localWatching.record(
      widget.api.source.id,
      watch: Watch(
        movie: movie,
        season: widget.episode.season,
        episodeIndex: widget.episode.index,
        positionMs: pos,
        durationMs: dur,
        updatedAt: DateTime.now(),
        source: widget.api.source.id,
      ),
    );
  }

  @override
  void dispose() {
    _saveTimer?.cancel();
    if (_video != null &&
        _video!.value.isInitialized &&
        _video!.value.position.inMilliseconds > 3000) {
      _saveProgress(); // ghi lần cuối trước khi thoát
    }
    _chewie?.dispose();
    _video?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          '${widget.movie.title} · ${widget.episode.label}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      body: _body(),
    );
  }

  Widget _body() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return ErrorView(message: ErrorView.friendly(_error!), onRetry: _load);
    }
    final chewie = _chewie!;
    final ratio =
        chewie.aspectRatio ??
        (chewie.videoPlayerController.value.isInitialized
            ? chewie.videoPlayerController.value.aspectRatio
            : 16 / 9);
    return Column(
      children: [
        AspectRatio(
          aspectRatio: ratio,
          child: Chewie(controller: chewie),
        ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.movie.title,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 4),
              Text(
                widget.episode.serverName.isNotEmpty
                    ? '${widget.episode.label} · ${widget.episode.serverName}'
                    : widget.episode.label,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ],
          ),
        ),
      ],
    );
  }
}
