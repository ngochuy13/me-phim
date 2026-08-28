import 'dart:async';

import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

import '../models/episode.dart';
import '../models/movie.dart';
import '../models/watch.dart';
import '../services/app_log.dart';
import '../services/movie_api.dart';
import '../services/prefs.dart';
import '../widgets/playback_settings_sheet.dart';
import '../widgets/status_views.dart';

/// Màn phát video với `media_kit` (libmpv) — phát HLS **m3u8** native trên cả
/// macOS lẫn iOS (video_player/chewie không chạy được HLS trên desktop).
///
/// Lưu vị trí xem: mỗi ~5s và lúc thoát (`dispose`) ghi qua [WatchProgressStore]
/// (vị trí mịn để seek lại) và [LocalWatchingStore] (bản tĩnh để render thẻ
/// "Đang xem"). Mở lại tập dở thì seek đúng chỗ cũ.
class PlayerPage extends StatefulWidget {
  final MovieApi api;
  final Prefs prefs;
  final Movie movie;
  final Episode episode;

  /// Bỏ qua tiến độ đã lưu — phát từ đầu (nút "Xem từ đầu" trên trang chi tiết).
  final bool startFromBeginning;
  const PlayerPage({
    super.key,
    required this.api,
    required this.prefs,
    required this.movie,
    required this.episode,
    this.startFromBeginning = false,
  });

  @override
  State<PlayerPage> createState() => _PlayerPageState();
}

class _PlayerPageState extends State<PlayerPage> {
  final Player _player = Player();
  VideoController? _videoController;
  bool _loading = true;
  Object? _error;

  Duration _lastPosition = Duration.zero;
  Duration _duration = Duration.zero;
  StreamSubscription<Duration>? _posSub;
  StreamSubscription<Duration?>? _durSub;
  StreamSubscription<PlaylistMode>? _modeSub;

  static const Duration _saveInterval = Duration(seconds: 5);
  Timer? _saveTimer;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    // Lấy tốc độ phát đã lưu trước khi mở — áp ngay khi stream sẵn sàng.
    _rate = widget.prefs.playbackRate;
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
      // Bước 2: gắn video controller + mở stream.
      final videoController = VideoController(_player);
      _videoController = videoController;
      await _player.open(Media(url));
      if (!mounted) return;
      setState(() => _loading = false);
      _attachListeners();
      // Áp tốc độ phát đã lưu (mặc định 1.0) ngay sau khi mở stream.
      _applyRate();
      _restoreProgress();
      _startSaving();
    } catch (e) {
      AppLog.instance.error('Player', 'Lỗi mở phát: $e');
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e;
      });
    }
  }

  /// Theo dõi vị trí/duration để render + lưu tiến độ khi thoát dùng giá trị mới.
  void _attachListeners() {
    _posSub = _player.stream.position.listen((d) => _lastPosition = d);
    _durSub = _player.stream.duration.listen((d) => _duration = d);
    _modeSub = _player.stream.playlistMode.listen((_) {});
  }

  /// Tốc độ phát hiện tại (mặc định 1.0, đọc từ Prefs khi mở stream).
  double _rate = 1.0;

  /// Áp tốc độ phát vào player (media_kit: tỉ lệ âm thanh + hình). Chỉ gọi khi
  /// player đã mở — trước đó `setRate` sẽ `await waitForPlayerInitialization`
  /// mãi không xong (Future treo im lặng). `_applyRate` đọc `_rate` tại thời
  /// điểm gọi nên sau open vẫn dùng giá trị mới nhất.
  void _applyRate() {
    if (_loading || _error != null) return;
    _player.setRate(_rate);
  }

  /// Người dùng chọn tốc độ trong sheet: áp vào player + lưu lại Prefs.
  Future<void> _onRateChanged(double rate) async {
    setState(() => _rate = rate);
    if (!_loading && _error == null) {
      try {
        await _player.setRate(rate);
      } catch (_) {
        // Player đã đóng giữa chừng — bỏ qua, không báo lỗi.
      }
    }
    await widget.prefs.savePlaybackRate(rate);
  }

  /// Mở sheet cài phát (chọn tốc độ). Hơi đổi phát hành mà không re-open player.
  void _openSettings() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (_) =>
          PlaybackSettingsSheet(value: _rate, onChanged: _onRateChanged),
    );
  }

  /// Mở lại tập đang dở -> seek đúng chỗ cũ (nếu tập khớp và có vị trí lưu).
  ///
  /// Bỏ qua khi [PlayerPage.startFromBeginning] — người dùng chọn "Từ đầu" nên
  /// không quay về điểm dở cũ (vị trí đã lưu của tập vẫn còn trong store).
  Future<void> _restoreProgress() async {
    if (widget.startFromBeginning) return;
    final spot = widget.prefs.watchProgress.spot(
      widget.api.source,
      movieId: widget.movie.id,
      season: widget.episode.season,
      episodeIndex: widget.episode.index,
    );
    final posMs = spot?.positionMs ?? 0;
    if (posMs <= 0) return;
    // Chỉ seek nếu chưa xem gần hết — tránh jump về cuối phim.
    final durMs = _duration.inMilliseconds;
    if (durMs <= 0 || posMs < durMs - 15000) {
      await _player.seek(Duration(milliseconds: posMs));
      _lastPosition = Duration(milliseconds: posMs);
    }
  }

  void _startSaving() {
    _saveTimer = Timer.periodic(_saveInterval, (_) => _saveProgress());
  }

  /// Ghi tiến độ hiện tại — lẫn vị trí mịn lẫn bản tĩnh cho tab "Đang xem".
  void _saveProgress() {
    final pos = _lastPosition.inMilliseconds;
    final dur = _duration.inMilliseconds;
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
    widget.prefs.localWatching.record(
      widget.api.source.id,
      watch: Watch(
        movie: widget.movie,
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
    if (_lastPosition.inMilliseconds > 3000) {
      _saveProgress(); // ghi lần cuối trước khi thoát
    }
    _posSub?.cancel();
    _durSub?.cancel();
    _modeSub?.cancel();
    _player.dispose();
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
        actions: [
          // Hiển thị tốc độ hiện tại làm nhãn cho nút mở sheet cài phát.
          Padding(
            padding: const EdgeInsets.only(right: 4),
            child: TextButton.icon(
              onPressed: _openSettings,
              icon: const Icon(Icons.speed_rounded, size: 20),
              label: Text(
                PlaybackSettingsSheet.formatRate(_rate),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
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
    final controller = _videoController!;
    return Column(
      // Kéo con rộng hết bề ngang -> khối tên phim bám mép trái như đã khai
      // `CrossAxisAlignment.start` bên dưới (mặc định center làm nó co lại
      // rồi nằm giữa).
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Khung phát nhận **phần cao còn lại** rồi mới thu về 16:9 bên trong —
        // để `AspectRatio` tự do là cửa sổ ngang bị tràn đáy (16:9 theo bề
        // ngang cao hơn cả body).
        Expanded(
          child: ColoredBox(
            color: Colors.black,
            child: Center(
              child: AspectRatio(
                aspectRatio: 16 / 9,
                child: Video(
                  controller: controller,
                  controls: MaterialVideoControls,
                ),
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.movie.title,
                style: Theme.of(context).textTheme.titleLarge,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 4),
              Text(
                widget.episode.serverName.isNotEmpty
                    ? '${widget.episode.label} · ${widget.episode.serverName}'
                    : widget.episode.label,
                style: Theme.of(context).textTheme.bodyMedium,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ],
    );
  }
}
