import '../models/watch.dart';
import 'movie_api.dart';
import 'new_episodes.dart';

/// Hỏi nguồn số tập hiện có của một phim "Đang xem" — phần việc mạng của
/// [NewEpisodeChecker].
///
/// Facade mượn theo nguồn, dùng lại giữa các phim cùng nguồn và thả ra ở
/// [dispose] — dựng một facade cho mỗi phim là dựng 20 client HTTP cho một lượt.
class WatchProbe {
  WatchProbe(this._home);

  /// Facade của nguồn đang chọn — mượn, không thả.
  final MovieApi _home;
  final Map<String, MovieApi> _apis = {};

  /// Nguồn lạ (file sao lưu từ bản khác) -> `(0, 0)` = không biết.
  Future<EpisodeCount> call(Watch w) async {
    final source = _home.sourceById(w.source);
    if (source == null) return const (latest: 0, index: 0);
    final api = _apis.putIfAbsent(
      w.source,
      () => w.source == _home.source.id ? _home : MovieApi(source: source),
    );
    final movie = await api.fetchMovieDetail(w.movie.id);
    final index = source.capabilities.episodeKeyById && w.episodeId.isNotEmpty
        ? await _indexOf(api, w)
        : 0;
    return (latest: movie.episodeCurrent, index: index);
  }

  /// Số thứ tự **hiện tại** của tập đang xem, tra theo id — YouTube tìm thêm
  /// phần cũ là phần đang xem bị đẩy lùi. `0` = không còn thấy tập đó.
  static Future<int> _indexOf(MovieApi api, Watch w) async {
    final episodes = await api.fetchEpisodes(w.movie.id);
    for (final e in episodes) {
      if (e.id == w.episodeId) return e.index;
    }
    return 0;
  }

  void dispose() {
    for (final api in _apis.values) {
      if (api != _home) api.dispose();
    }
  }
}
