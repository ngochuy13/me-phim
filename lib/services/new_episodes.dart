import 'dart:async';

import '../models/watch.dart';
import 'local_watching.dart';

/// Kết quả hỏi nguồn: [latest] = số tập đã ra; [index] = số thứ tự hiện tại
/// của tập đang xem (chỉ nguồn khoá tập theo id tra được). `0` = không biết.
typedef EpisodeCount = ({int latest, int index});

/// Hỏi nguồn của mục "Đang xem" [watch] xem phim hiện đã ra bao nhiêu tập.
/// Người gọi nuốt lỗi, không ném ra ngoài.
typedef EpisodeCountProbe = Future<EpisodeCount> Function(Watch watch);

/// Đi soát danh sách "Đang xem" xem phim nào vừa ra tập mới.
///
/// App biết người dùng xem tới tập nào nhưng không bao giờ tự biết phim đã ra
/// thêm — phải đi hỏi lại nguồn. Lượt soát vì thế là hàng chục request tới
/// nhiều nguồn khác nhau, nên nó bị siết ba tầng: [ttl] (mỗi phim nửa tiếng mới
/// hỏi lại), [limit] (mỗi lượt tối đa bằng này phim) và [concurrency] (bằng này
/// request cùng lúc). Chạy ngầm, hỏng thì im lặng — không soát được không phải
/// là lỗi đáng chặn màn hình.
class NewEpisodeChecker {
  NewEpisodeChecker({
    required this._store,
    required this._probe,
    this.ttl = const Duration(minutes: 30),
    this.limit = 20,
    this.concurrency = 3,
    this.timeout = const Duration(seconds: 8),
  });

  final LocalWatchingStore _store;
  final EpisodeCountProbe _probe;

  /// Một phim đã hỏi rồi thì nghỉ chừng này mới hỏi lại.
  final Duration ttl;

  /// Số phim tối đa của một lượt soát.
  final int limit;

  /// Số request chạy song song.
  final int concurrency;

  /// Hạn chờ mỗi request. Nguồn treo không được phép giữ cả lượt soát.
  final Duration timeout;

  bool _running = false;

  /// Đang có một lượt soát chạy dở hay không — mở đi mở lại tab không đẻ ra
  /// nhiều lượt chồng nhau.
  bool get running => _running;

  /// Chạy một lượt soát. Trả về **số phim vừa có thêm tập**.
  Future<int> run({DateTime? now}) async {
    if (_running) return 0;
    final due = _store.dueForCheck(ttl: ttl, limit: limit, now: now);
    if (due.isEmpty) return 0;

    _running = true;
    try {
      // Hỏi song song, ghi tuần tự: mỗi lượt ghi là đọc-sửa-lưu nguyên cả kho,
      // để hai worker cùng ghi thì bản của đứa này đè mất bản của đứa kia.
      final results = <({Watch watch, EpisodeCount count})>[];
      final queue = List.of(due);
      Future<void> worker() async {
        while (queue.isNotEmpty) {
          final w = queue.removeAt(0);
          EpisodeCount count = (latest: 0, index: 0);
          try {
            count = await _probe(w).timeout(timeout);
          } catch (_) {
            // hỏi hụt: vẫn đóng dấu giờ để lượt sau lùi lại
          }
          results.add((watch: w, count: count));
        }
      }

      await Future.wait([
        for (var i = 0; i < concurrency && i < due.length; i++) worker(),
      ]);

      var fresh = 0;
      for (final r in results) {
        final w = r.watch;
        final (:latest, :index) = r.count;
        if (await _store.noteLatest(
          w.source,
          w.movie.id,
          latest,
          index: index,
          now: now,
        )) {
          fresh++;
        }
      }
      return fresh;
    } finally {
      _running = false;
    }
  }
}
