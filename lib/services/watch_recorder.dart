import '../models/episode.dart';
import '../models/movie.dart';
import '../models/watch.dart';
import 'app_log.dart';
import 'movie_api.dart';
import 'prefs.dart';
import 'sync/sync_service.dart';

/// Ghi / đọc tiến độ xem của **một phim** — dùng chung cho mọi màn phát
/// (media_kit cho m3u8, trình phát nhúng cho YouTube), để hai màn không mỗi
/// nơi một cách ghi rồi tab "Đang xem" lệch nhau.
class WatchRecorder {
  const WatchRecorder({
    required this.prefs,
    required this.source,
    required this.movie,
  });

  final Prefs prefs;
  final MovieSource source;
  final Movie movie;

  /// Vị trí đã lưu của [ep] (ms), 0 nếu chưa xem.
  int savedPositionMs(Episode ep) =>
      prefs.watchProgress
          .spot(
            source,
            movieId: movie.id,
            season: ep.season,
            episodeIndex: ep.index,
            episodeId: _idOf(ep),
          )
          ?.positionMs ??
      0;

  String _idOf(Episode ep) => source.capabilities.episodeIdOf(ep);

  /// Ghi vị trí mịn (để seek lại) + bản tĩnh cho tab "Đang xem", rồi hẹn đồng
  /// bộ. Hẹn chứ không đẩy ngay: màn phát gọi hàm này đều đặn vài giây một lần.
  void save(Episode ep, {required Duration position, required Duration total}) {
    final pos = position.inMilliseconds;
    final dur = total.inMilliseconds;
    if (pos > 0 && dur > 0) {
      AppLog.instance.info(
        'Tiến độ',
        '${movie.title} · ${ep.label}: $pos ms / $dur ms',
      );
    }
    prefs.watchProgress.save(
      source,
      movieId: movie.id,
      season: ep.season,
      episodeIndex: ep.index,
      episodeId: _idOf(ep),
      positionMs: pos,
      durationMs: dur,
    );
    prefs.localWatching.record(
      source.id,
      watch: Watch(
        movie: movie,
        season: ep.season,
        episodeIndex: ep.index,
        episodeId: _idOf(ep),
        episodeName: source.capabilities.episodeNameOf(ep),
        positionMs: pos,
        durationMs: dur,
        updatedAt: DateTime.now(),
        source: source.id,
      ),
    );
    SyncService.instance.schedule();
  }
}
