import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

import '../models/episode.dart';
import '../models/movie.dart';
import '../models/watch.dart';
import '../services/app_log.dart';
import '../services/movie_api.dart';
import '../services/prefs.dart';
import '../services/sync/sync_service.dart';
import '../theme/tokens.dart';
import '../widgets/episode_list_sheet.dart';
import '../widgets/playback_settings_sheet.dart';
import '../widgets/skeleton.dart';
import '../widgets/status_views.dart';

/// Màn phát video với `media_kit` (libmpv) — phát HLS **m3u8** native trên cả
/// macOS lẫn iOS (video_player/chewie không chạy được HLS trên desktop).
///
/// Lưu vị trí xem: mỗi ~5s và lúc thoát (`dispose`) ghi qua [WatchProgressStore]
/// (vị trí mịn để seek lại) và [LocalWatchingStore] (bản tĩnh để render thẻ
/// "Đang xem"). Mở lại tập dở thì seek đúng chỗ cũ.
///
/// Nhận cả [episodes] để chuyển tập **ngay trong màn phát**: xem xong tập 3 mà
/// phải thoát ra trang chi tiết rồi cuộn tìm tập 4 là thao tác thừa của mọi tối.
class PlayerPage extends StatefulWidget {
  final MovieApi api;
  final Prefs prefs;
  final Movie movie;
  final Episode episode;

  /// Cả danh sách tập của phim (nếu nơi gọi có) — để nhảy tập trước/sau.
  final List<Episode> episodes;

  /// Bỏ qua tiến độ đã lưu — phát từ đầu (nút "Xem từ đầu" trên trang chi tiết).
  final bool startFromBeginning;
  const PlayerPage({
    super.key,
    required this.api,
    required this.prefs,
    required this.movie,
    required this.episode,
    this.episodes = const [],
    this.startFromBeginning = false,
  });

  @override
  State<PlayerPage> createState() => _PlayerPageState();
}

class _PlayerPageState extends State<PlayerPage>
    with WidgetsBindingObserver {
  final Player _player = Player();
  VideoController? _videoController;
  bool _loading = true;
  Object? _error;

  /// Tập đang phát — đổi được ngay trong màn (nút tập trước/sau).
  late Episode _episode = widget.episode;

  Duration _lastPosition = Duration.zero;
  Duration _duration = Duration.zero;
  StreamSubscription<Duration>? _posSub;
  StreamSubscription<Duration?>? _durSub;
  StreamSubscription<bool>? _completedSub;

  static const Duration _saveInterval = Duration(seconds: 5);
  Timer? _saveTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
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
      final resolved = await widget.api.resolveStream(_episode);
      final url = resolved.streamUrl;
      if (url == null || url.isEmpty) {
        throw const ApiException('Nguồn không trả link phát cho tập này.');
      }
      AppLog.instance.success(
        'Player',
        'Lấy link phát "${_episode.label}": ${url.split('/').last}',
      );
      if (!mounted) return;
      // Bước 2: gắn video controller + mở stream. Controller chỉ dựng một lần —
      // đổi tập thì `open` lại trên cùng player, dựng thêm VideoController mới
      // là rò texture của nền tảng.
      _videoController ??= VideoController(_player);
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
    _posSub ??= _player.stream.position.listen((d) => _lastPosition = d);
    _durSub ??= _player.stream.duration.listen((d) => _duration = d);
    _completedSub ??= _player.stream.completed.listen((done) {
      if (done && mounted) _onCompleted();
    });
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

  /// Mở sheet cài phát (tốc độ + tự phát tập sau). Hơi đổi phát hành mà không
  /// re-open player.
  void _openSettings() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (_) => PlaybackSettingsSheet(
        value: _rate,
        onChanged: _onRateChanged,
        autoplayNext: _autoplayNext,
        onAutoplayChanged: _onAutoplayChanged,
      ),
    );
  }

  /// Tự phát tập sau — đọc từ Prefs lúc mở player, đổi được ngay trong sheet.
  late bool _autoplayNext = widget.prefs.autoplayNext;

  Future<void> _onAutoplayChanged(bool value) async {
    setState(() => _autoplayNext = value);
    await widget.prefs.saveAutoplayNext(value);
  }

  /// Mở danh sách tập ngay trong màn phát — nhảy bất kỳ tập nào mà không phải
  /// thoát ra trang chi tiết (port `reader_chapter_list_sheet` của chu).
  Future<void> _openEpisodeList() async {
    if (widget.episodes.isEmpty) return;
    final picked = await showEpisodeList(
      context,
      episodes: widget.episodes,
      current: _episode,
      progress: widget.prefs.watchProgress.movieProgress(
        widget.api.source,
        widget.movie.id,
      ),
    );
    if (picked == null || !mounted) return;
    if (_indexOfEpisode(picked) == _index) return; // bấm đúng tập đang phát
    await _goTo(picked);
  }

  /// Vị trí của [ep] trong `widget.episodes`; -1 nếu không khớp.
  int _indexOfEpisode(Episode ep) {
    for (var i = 0; i < widget.episodes.length; i++) {
      final e = widget.episodes[i];
      if (e.season == ep.season && e.index == ep.index) return i;
    }
    return -1;
  }

  // ----- Chuyển tập -----

  /// Vị trí của tập đang phát trong [PlayerPage.episodes]; -1 nếu không có danh
  /// sách (mở thẳng từ tab "Đang xem" chẳng hạn).
  int get _index => _indexOfEpisode(_episode);

  Episode? get _prevEpisode {
    final i = _index;
    return i > 0 ? widget.episodes[i - 1] : null;
  }

  Episode? get _nextEpisode {
    final i = _index;
    return i >= 0 && i + 1 < widget.episodes.length
        ? widget.episodes[i + 1]
        : null;
  }

  /// Đổi tập tại chỗ: ghi nốt tiến độ tập cũ rồi mở link tập mới.
  Future<void> _goTo(Episode ep) async {
    if (_lastPosition.inMilliseconds > 3000) _saveProgress();
    _saveTimer?.cancel();
    _lastPosition = Duration.zero;
    _duration = Duration.zero;
    setState(() => _episode = ep);
    await _load();
  }

  /// Hết tập -> sang tập sau. Mặc định chỉ **mời** bằng snackbar (đang xem cùng
  /// người khác mà máy tự nhảy tập là mất kiểm soát); bật "Tự phát tập sau"
  /// trong sheet cài phát thì phát liền tập kế.
  void _onCompleted() {
    final next = _nextEpisode;
    if (next == null) return;
    if (_autoplayNext) {
      _goTo(next);
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Xong ${_episode.label}.'),
        duration: const Duration(seconds: 12),
        action: SnackBarAction(
          label: 'Xem ${next.label}',
          onPressed: () => _goTo(next),
        ),
      ),
    );
  }

  /// Mở lại tập đang dở -> seek đúng chỗ cũ (nếu tập khớp và có vị trí lưu).
  ///
  /// Bỏ qua khi [PlayerPage.startFromBeginning] — người dùng chọn "Từ đầu" nên
  /// không quay về điểm dở cũ (vị trí đã lưu của tập vẫn còn trong store).
  Future<void> _restoreProgress() async {
    // Chỉ bỏ qua cho đúng tập được yêu cầu phát từ đầu; nhảy sang tập khác
    // trong cùng phiên thì vẫn phải seek về chỗ dở của tập đó.
    if (widget.startFromBeginning && _episode == widget.episode) return;
    final spot = widget.prefs.watchProgress.spot(
      widget.api.source,
      movieId: widget.movie.id,
      season: _episode.season,
      episodeIndex: _episode.index,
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
    _saveTimer?.cancel();
    _saveTimer = Timer.periodic(_saveInterval, (_) => _saveProgress());
  }

  /// Ghi tiến độ hiện tại — lẫn vị trí mịn lẫn bản tĩnh cho tab "Đang xem".
  void _saveProgress() {
    final pos = _lastPosition.inMilliseconds;
    final dur = _duration.inMilliseconds;
    if (pos > 0 && dur > 0) {
      AppLog.instance.info(
        'Tiến độ',
        '${widget.movie.title} · ${_episode.label}: $pos ms / $dur ms',
      );
    }
    widget.prefs.watchProgress.save(
      widget.api.source,
      movieId: widget.movie.id,
      season: _episode.season,
      episodeIndex: _episode.index,
      positionMs: pos,
      durationMs: dur,
    );
    widget.prefs.localWatching.record(
      widget.api.source.id,
      watch: Watch(
        movie: widget.movie,
        season: _episode.season,
        episodeIndex: _episode.index,
        positionMs: pos,
        durationMs: dur,
        updatedAt: DateTime.now(),
        source: widget.api.source.id,
      ),
    );
    // Hẹn đẩy lên chứ không đẩy ngay: hàm này chạy đều đặn suốt lúc phát
    // ([_saveInterval]), đẩy từng lần là đốt sạch hạn mức ghi mỗi ngày.
    SyncService.instance.schedule();
  }

  /// App bị thu nhỏ / chuyển nền giữa chừng: ghi nốt tiến độ ngay thay vì đợi
  /// chu kỳ 5s — không mất vài giây cuối khi app bị treo/gỡ khỏi bộ nhớ trước
  /// khi `dispose` chạy.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused) {
      _saveProgress();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _saveTimer?.cancel();
    if (_lastPosition.inMilliseconds > 3000) {
      _saveProgress(); // ghi lần cuối trước khi thoát
    }
    _posSub?.cancel();
    _durSub?.cancel();
    _completedSub?.cancel();
    _player.dispose();
    super.dispose();
  }

  /// Phím điều hướng tập trên desktop. media_kit dành Space/`←`/`→`/`f` cho
  /// phát/tua/toàn màn hình nên ta dùng `[`/`]` cho tập trước/sau và `l` cho mở
  /// danh sách tập. Handle qua `Focus.onKeyEvent` vì hành động tuỳ state (tập
  /// đầu không có nút trước, …) — `Shortcuts` tĩnh không diễn tả được.
  KeyEventResult _onKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    final next = _nextEpisode;
    final prev = _prevEpisode;
    if (key == LogicalKeyboardKey.bracketRight && next != null) {
      _goTo(next);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.bracketLeft && prev != null) {
      _goTo(prev);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyL && widget.episodes.length > 2) {
      _openEpisodeList();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final prev = _prevEpisode;
    final next = _nextEpisode;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          '${widget.movie.title} · ${_episode.label}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          if (prev != null)
            IconButton(
              onPressed: () => _goTo(prev),
              tooltip: 'Tập trước (${prev.label})',
              icon: const Icon(Icons.skip_previous_rounded),
            ),
          if (next != null)
            IconButton(
              onPressed: () => _goTo(next),
              tooltip: 'Tập sau (${next.label})',
              icon: const Icon(Icons.skip_next_rounded),
            ),
          // Danh sách tập đầy đủ — nhảy bất kỳ tập nào. Chỉ đáng hiện khi có vài
          // tập trở lên; phim lẻ / vài tập thì nút trước-sau là đủ.
          if (widget.episodes.length > 2)
            IconButton(
              onPressed: _openEpisodeList,
              tooltip: 'Danh sách tập',
              icon: const Icon(Icons.format_list_bulleted_rounded),
            ),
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
      body: Focus(
        // Để phím tắt tập bắt được ta cần focus — đặt lên khối body (không lên
        // toàn Scaffold, tránh nuốt phím của AppBar/video controls).
        autofocus: true,
        onKeyEvent: _onKeyEvent,
        child: _body(),
      ),
    );
  }

  Widget _body() {
    if (_loading) return const _PlayerSkeleton();
    if (_error != null) {
      return ErrorView(message: ErrorView.friendly(_error!), onRetry: _load);
    }
    final controller = _videoController!;
    // Màn thấp (điện thoại xoay ngang) thì bỏ hẳn khối chữ dưới khung phát —
    // tên phim đã có trên AppBar, còn 90px kia là 20% chiều cao khung hình.
    final short = MediaQuery.sizeOf(context).height < 500;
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
        if (!short) _infoBar(),
      ],
    );
  }

  Widget _infoBar() {
    final theme = Theme.of(context);
    final next = _nextEpisode;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    widget.movie.title,
                    style: theme.textTheme.titleLarge,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _episode.serverName.isNotEmpty
                        ? '${_episode.label} · ${_episode.serverName}'
                        : _episode.label,
                    style: theme.textTheme.bodyMedium,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            if (next != null) ...[
              const SizedBox(width: AppSpace.normal),
              FilledButton.tonalIcon(
                onPressed: () => _goTo(next),
                icon: const Icon(Icons.skip_next_rounded, size: 18),
                label: const Text('Tập sau'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Khung xương lúc đang hỏi link phát: đúng dáng màn phát (khung đen 16:9 +
/// hai dòng chữ) nên khi video vào không có cú nhảy layout nào.
class _PlayerSkeleton extends StatelessWidget {
  const _PlayerSkeleton();

  @override
  Widget build(BuildContext context) {
    final short = MediaQuery.sizeOf(context).height < 500;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: ColoredBox(
            color: Colors.black,
            child: Center(
              child: AspectRatio(
                aspectRatio: 16 / 9,
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const SizedBox(
                        width: 28,
                        height: 28,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          color: Colors.white70,
                        ),
                      ),
                      const SizedBox(height: AppSpace.normal),
                      Text(
                        'Đang lấy link phát…',
                        style: Theme.of(
                          context,
                        ).textTheme.bodySmall?.copyWith(color: Colors.white70),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        if (!short)
          const Padding(
            padding: EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SkeletonBox(height: 20, width: 220),
                SizedBox(height: 8),
                SkeletonBox(height: 14, width: 140),
              ],
            ),
          ),
      ],
    );
  }
}
