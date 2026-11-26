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
import '../services/youtube_parts.dart';
import '../theme/tokens.dart';
import '../widgets/status_views.dart';
import '../widgets/youtube_parts_list.dart';
import '../widgets/youtube_video_info.dart';

/// Màn phát cho nguồn [Playback.youtube]: trình phát nhúng chính chủ của
/// YouTube (iframe trong WebView), không bóc link video.
///
/// Bộ nhiều phần phát liền mạch trong cùng một trình phát: hết phần này tự
/// sang phần sau, hoặc chọn phần trong danh sách. Tiến độ ghi qua
/// [WatchRecorder] như màn m3u8, theo từng phần.
class YouTubePlayerPage extends StatefulWidget {
  const YouTubePlayerPage({
    super.key,
    required this.api,
    required this.prefs,
    required this.movie,
    required this.episode,
    this.episodes = const [],
    this.startFromBeginning = false,
  });

  final MovieApi api;
  final Prefs prefs;
  final Movie movie;
  final Episode episode;
  final List<Episode> episodes;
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
  late final YouTubeParts _parts = YouTubeParts(widget.api);

  final YoutubePlayerController _controller = YoutubePlayerController(
    params: const YoutubePlayerParams(
      showFullscreenButton: true,
      strictRelatedVideos: true,
      interfaceLanguage: 'vi',
      captionLanguage: 'vi',
    ),
  );

  late Episode _current = widget.episode;
  List<Episode> _episodes = const [];
  String _videoId = '';
  String? _error;
  Duration _position = Duration.zero;

  /// Đã thấy phần hiện tại chạy — trạng thái "ended" cũ của phần trước còn
  /// sót trong value lúc vừa đổi video thì không được tính là hết phần này.
  bool _sawPlaying = false;
  StreamSubscription<YoutubeVideoState>? _stateSub;
  StreamSubscription<YoutubePlayerValue>? _valueSub;
  Timer? _saveTimer;

  @override
  void initState() {
    super.initState();
    _stateSub = _controller.videoStateStream.listen(
      (s) => _position = s.position,
    );
    _valueSub = _controller.listen(_onValue);
    _saveTimer = Timer.periodic(_saveInterval, (_) => _save());
    unawaited(_start());
  }

  Future<void> _start() async {
    final parts = await _parts.load(
      widget.movie,
      widget.episode,
      widget.episodes,
    );
    if (!mounted) return;
    setState(() => _episodes = parts);
    await _play(
      YouTubeParts.match(parts, widget.episode),
      resume: !widget.startFromBeginning,
    );
  }

  /// Mở [ep] trong trình phát đang có; [resume] = tua tới chỗ dở đã lưu.
  Future<void> _play(Episode ep, {bool resume = true}) async {
    _save(); // chốt tiến độ phần đang xem trước khi đổi
    setState(() {
      _current = ep;
      _error = null;
      _sawPlaying = false;
      _position = Duration.zero;
    });
    try {
      final id = await _parts.videoIdOf(ep);
      if (!mounted || !identical(_current, ep)) return;
      _videoId = id;
      final ms = resume ? _recorder.savedPositionMs(ep) : 0;
      await _controller.loadVideoById(
        videoId: id,
        startSeconds: ms > 0 ? ms / 1000 : null,
      );
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  /// Hết phần -> tự sang phần sau (một lần cho mỗi phần).
  void _onValue(YoutubePlayerValue value) {
    if (value.playerState == PlayerState.playing) _sawPlaying = true;
    if (value.playerState != PlayerState.ended || !_sawPlaying) return;
    _sawPlaying = false;
    final at = _episodes.indexWhere(
      (e) => e.season == _current.season && e.index == _current.index,
    );
    if (at >= 0 && at + 1 < _episodes.length) {
      unawaited(_play(_episodes[at + 1], resume: false));
    }
  }

  void _save() {
    final total = _controller.value.metaData.duration;
    if (_videoId.isEmpty || _position.inSeconds < 3 || total == Duration.zero) {
      return;
    }
    _recorder.save(_current, position: _position, total: total);
  }

  @override
  void dispose() {
    _saveTimer?.cancel();
    _save(); // ghi lần cuối trước khi thoát
    _stateSub?.cancel();
    _valueSub?.cancel();
    _controller.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.movie.title, maxLines: 1)),
      body: ListView(
        padding: const EdgeInsets.only(bottom: AppSpace.section),
        children: [
          _playerOrError(YoutubePlayer(controller: _controller)),
          YouTubeVideoInfo(movie: widget.movie, part: _current),
          YouTubePartsList(
            parts: _episodes,
            current: _current,
            onSelect: (ep) => _play(ep, resume: true),
          ),
          YouTubeDescription(widget.movie.description),
        ],
      ),
    );
  }

  /// Không tìm được phần / chủ kênh chặn nhúng / video bị gỡ -> nói rõ + lối
  /// mở bằng app YouTube.
  Widget _playerOrError(Widget player) => YoutubeValueBuilder(
    controller: _controller,
    builder: (context, value) {
      final message = _error ?? _errorText(value.error);
      if (message == null) return player;
      return EmptyView(
        icon: Icons.ondemand_video_outlined,
        message: message,
        action: _videoId.isEmpty
            ? null
            : FilledButton.icon(
                onPressed: _openInYouTube,
                icon: const Icon(Icons.open_in_new_rounded),
                label: const Text('Mở trên YouTube'),
              ),
      );
    },
  );

  static String? _errorText(YoutubeError e) => switch (e) {
    YoutubeError.none => null,
    YoutubeError.notEmbeddable || YoutubeError.sameAsNotEmbeddable =>
      'Chủ kênh không cho phát video này ngoài YouTube.',
    YoutubeError.videoNotFound ||
    YoutubeError.cannotFindVideo => 'Video đã bị gỡ khỏi YouTube.',
    _ => 'Không phát được video này.',
  };

  Future<void> _openInYouTube() => launchUrl(
    Uri.parse(YouTubeFeedParser.watchUrl(_videoId)),
    mode: LaunchMode.externalApplication,
  );
}
