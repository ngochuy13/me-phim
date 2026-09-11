import 'dart:async';
import 'dart:collection';
import 'dart:math' as math;

import '../../models/movie.dart';
import '../movie_api.dart';
import 'source_api_pool.dart';
import 'movie_merge.dart';

/// Nạp một trang của **một** nguồn.
///
/// Trả `null` = nguồn này không phục vụ được bộ lọc hiện tại (vd người dùng
/// lọc theo một thể loại nguồn đó không có) -> bỏ nguồn khỏi lượt gom, khác
/// hẳn với `[]` nghĩa là "đã hết phim".
typedef SourcePageLoader =
    Future<List<Movie>?> Function(MovieApi api, int page);

/// Gom danh sách phim từ **nhiều nguồn** thành một dòng chảy duy nhất.
///
/// Cách chạy là *đệm + xen kẽ vòng tròn*: lượt đầu gọi trang-1 của mọi nguồn
/// (giới hạn [_kConcurrency] request cùng lúc), giữ kết quả trong đệm riêng của
/// từng nguồn, rồi rút xoay vòng mỗi nguồn một phim. Nguồn nào cạn đệm mới bị
/// gọi trang tiếp.
///
/// Vì sao không gọi thẳng "trang N của tất cả các nguồn" mỗi lần cuộn: với cả
/// chục nguồn đang bật thì mỗi lần chạm đáy là chừng ấy request và vài trăm phim
/// đổ vào một lượt — nóng máy, tốn pin, RAM ảnh poster phình trên iPhone. Đệm
/// cho phép mỗi lần cuộn chỉ đụng tới vài nguồn vừa cạn.
///
/// Xen kẽ vòng tròn cũng là thứ quyết định **thứ tự** hiển thị: trang chủ trộn
/// đều các nguồn thay vì 20 phim của nguồn A rồi mới tới nguồn B. Không sắp
/// lại theo ngày cập nhật vì quá nửa số nguồn không trả trường đó — sắp theo
/// một trường phần lớn là `null` chỉ tạo ra thứ tự ngẫu nhiên trông có vẻ đúng.
class MultiSourceFeed {
  MultiSourceFeed({
    required SourceApiPool pool,
    required List<MovieSource> sources,
    required SourcePageLoader load,
    MovieSource? preferred,
    bool requireStream = false,
    bool sortByDate = false,
    // ignore: prefer_initializing_formals — tham số public, field private
  }) : _pool = pool,
       // ignore: prefer_initializing_formals — tham số public, field private
       _load = load,
       _lanes = [for (final s in sources) _Lane(s)],
       // ignore: prefer_initializing_formals — tham số public, field private
       _sortByDate = sortByDate,
       // ignore: prefer_initializing_formals — tham số public, field private
       _requireStream = requireStream,
       _merger = MovieMerger(
         preferredSourceId: preferred?.id,
         requireStream: requireStream,
         // Tra khả năng phát từ **chính danh sách nguồn của lượt gom này**,
         // không đi vòng qua `SourceRegistry.byId` — id lạ ở đó lùi về nguồn
         // mặc định (đang là một nguồn phát được), nên mọi nguồn sẽ trông như
         // xem được và bộ lọc "chỉ hiện phim xem được" thành vô dụng.
         canStream: _streamableIds(sources).contains,
       );

  /// Id các nguồn phát được trong [sources].
  static Set<String> _streamableIds(List<MovieSource> sources) => {
    for (final s in sources)
      if (s.capabilities.streams) s.id,
  };

  final SourceApiPool _pool;
  final SourcePageLoader _load;
  final List<_Lane> _lanes;
  final MovieMerger _merger;

  /// Sắp lượt vừa gom theo ngày cập nhật — xem [_applyDateOrder].
  final bool _sortByDate;

  /// Chỉ phát phim có nguồn xem được — xem [exhausted].
  final bool _requireStream;

  /// Số phim trả về mỗi lượt — đủ kín 2-3 màn hình mà không nạp thừa.
  static const int batchSize = 24;

  /// Số request song song tối đa. Đặt thấp có chủ ý: mở 37 kết nối cùng lúc
  /// trên mạng di động thì các nguồn tự làm chậm lẫn nhau, và iOS bóp băng
  /// thông tiến trình nền.
  static const int _kConcurrency = 6;

  /// Hạn chờ riêng cho mỗi nguồn trong một lượt gom, ngắn hơn hạn chờ chung của
  /// `SourceHttp` (20s): ở đây một nguồn ì không được phép giữ cả trang chủ.
  static const Duration _kLaneTimeout = Duration(seconds: 12);

  /// Bỏ kết quả của lượt tải đã bị [reset] cắt ngang.
  int _generation = 0;

  /// Tình hình lượt gom — UI đọc để nói rõ đang lấy phim từ mấy nguồn và
  /// mấy nguồn đang lỗi, thay vì để "thiếu phim" thành chuyện bí ẩn.
  FeedScope get scope => FeedScope(
    total: _lanes.length,
    failed: _lanes.where((l) => l.failed).length,
  );

  /// Đã vét sạch mọi nguồn còn đưa được phim lên màn chưa.
  ///
  /// Khi bật `requireStream` thì chỉ tính **nguồn phát**: phim metadata chỉ lọt
  /// qua nhờ gộp với bản của một nguồn phát, nên nguồn phát cạn là hết phim —
  /// dù Jikan còn cả nghìn trang. Tính cả nguồn metadata thì [nextBatch] cày hết
  /// từng ấy trang rồi vứt sạch, spinner quay cả phút mới chịu báo hết.
  bool get exhausted => _lanes.every((l) => l.drained || !_surfaces(l));

  /// Nguồn này tự đưa được phim lên màn không (xem [exhausted]).
  bool _surfaces(_Lane lane) =>
      !_requireStream || lane.source.capabilities.streams;

  /// Bắt đầu lại từ đầu (kéo làm mới / đổi bộ lọc): xoá đệm, quên những phim
  /// đã phát, và cho các nguồn từng lỗi một cơ hội nữa.
  void reset() {
    _generation++;
    for (final lane in _lanes) {
      lane.reset();
    }
    _merger.reset();
  }

  /// Lượt phim kế tiếp, đã gộp bản trùng giữa các nguồn. Rỗng = hết thật.
  Future<List<Movie>> nextBatch() async {
    final generation = _generation;
    final out = <Movie>[];
    // Lặp cho tới khi có ít nhất một phim mới: cả một lượt có thể bị gộp/loại
    // sạch (toàn bản trùng của phim đã hiện). Trả rỗng lúc đó là báo cho
    // danh sách "hết phim" trong khi còn hàng chục nguồn chưa đụng tới.
    while (out.isEmpty && !exhausted) {
      await _refill();
      if (_generation != generation) return const [];
      final raw = _drain();
      if (raw.isEmpty) break;
      out.addAll(_merger.take(raw));
    }
    if (_sortByDate) _applyDateOrder(out);
    return out;
  }

  /// Sắp lượt vừa gom theo **ngày cập nhật mới nhất**.
  ///
  /// Chỉ đảo chỗ những phim *có* ngày, và trả chúng về đúng những ô mà chúng
  /// đang chiếm; phim không có ngày giữ nguyên vị trí xen kẽ vòng tròn.
  ///
  /// Vì sao không làm kiểu "có ngày lên trước, không ngày xuống cuối": nguồn
  /// nào không trả ngày sẽ bị đẩy xuống đáy **mọi lượt**, tức là biến mất khỏi
  /// trang chủ — đúng cái việc gom đa nguồn sinh ra để tránh. Ở app phim thì
  /// đúng các nguồn metadata hay thiếu trường này nhất.
  ///
  /// Chỉ sắp trong phạm vi **một lượt**: sắp lại cả danh sách đang hiển thị thì
  /// thẻ nhảy chỗ ngay dưới ngón tay người đang cuộn.
  static void _applyDateOrder(List<Movie> batch) {
    final slots = <int>[];
    final dated = <Movie>[];
    for (var i = 0; i < batch.length; i++) {
      if (batch[i].updatedAt == null) continue;
      slots.add(i);
      dated.add(batch[i]);
    }
    dated.sort((a, b) => b.updatedAt!.compareTo(a.updatedAt!));
    for (var i = 0; i < slots.length; i++) {
      batch[slots[i]] = dated[i];
    }
  }

  /// Nạp trang kế tiếp cho các nguồn đang cạn đệm — **theo từng đợt
  /// [_kConcurrency] nguồn, đủ hàng thì dừng**.
  ///
  /// Chờ cho xong cả 37 nguồn rồi mới vẽ là trang chủ đứng hình vài giây mỗi
  /// lần mở app, đúng bằng nguồn chậm nhất. Nạp theo đợt thì màn đầu hiện ngay
  /// sau đợt đầu; các nguồn còn lại vẫn "đói" và sẽ được nạp ở lượt cuộn sau,
  /// nên không nguồn nào bị bỏ rơi.
  Future<void> _refill() async {
    final hungry = [
      for (final lane in _lanes)
        if (lane.live && lane.buffer.isEmpty) lane,
    ];
    for (var i = 0; i < hungry.length; i += _kConcurrency) {
      final wave = hungry.sublist(
        i,
        math.min(i + _kConcurrency, hungry.length),
      );
      await Future.wait([for (final lane in wave) _fetchLane(lane)]);
      if (_buffered >= batchSize) return; // đủ kín màn, để dành nguồn sau
    }
  }

  /// Tổng số phim đang nằm trong đệm của mọi nguồn.
  int get _buffered => _lanes.fold(0, (sum, lane) => sum + lane.buffer.length);

  /// Ghi nhận các phim đã hiện sẵn trên màn (dựng lại từ cache đĩa) là "đã
  /// phát", để lượt gom kế tiếp không đổ lại đúng những phim đó.
  ///
  /// Không có bước này thì mở app -> render cache -> cuộn xuống là gặp lại y
  /// nguyên danh sách vừa đọc, vì các nguồn đều bắt đầu lại từ trang 1.
  void skip(Iterable<Movie> shown) => _merger.take(shown.toList());

  Future<void> _fetchLane(_Lane lane) async {
    final generation = _generation;
    try {
      final list = await _load(
        // Dùng thẳng `MovieSource` của lane, không đi vòng qua id: nguồn có thể
        // không nằm trong `SourceRegistry` (test, hoặc nguồn dựng động), mà tra
        // ngược theo id thì nó lặng lẽ lùi về nguồn mặc định và lượt gom đọc
        // nhầm kho.
        _pool.forSource(lane.source),
        lane.page,
      ).timeout(_kLaneTimeout);
      if (_generation != generation) return;
      if (list == null || list.isEmpty) {
        lane.done = true; // không phục vụ bộ lọc này, hoặc đã hết phim
        return;
      }
      lane.page++;
      lane.buffer.addAll([for (final s in list) s.withOrigin(lane.source.id)]);
    } catch (_) {
      // Một site chết không được phép làm hỏng cả trang chủ. Đánh dấu bỏ cuộc
      // tới hết phiên gom này; [reset] (kéo làm mới) cho nó cơ hội trở lại.
      if (_generation == generation) lane.failed = true;
    }
  }

  /// Rút [batchSize] phim, xoay vòng mỗi nguồn một phim.
  List<Movie> _drain() {
    final out = <Movie>[];
    var served = true;
    while (out.length < batchSize && served) {
      served = false;
      for (final lane in _lanes) {
        if (lane.buffer.isEmpty) continue;
        out.add(lane.buffer.removeFirst());
        served = true;
        if (out.length >= batchSize) break;
      }
    }
    return out;
  }
}

/// Một nguồn trong lượt gom: con trỏ trang + đệm phim chưa phát.
class _Lane {
  _Lane(this.source);

  final MovieSource source;
  final Queue<Movie> buffer = Queue<Movie>();
  int page = 1;

  /// Đã vét hết phim, hoặc nguồn không phục vụ được bộ lọc hiện tại.
  bool done = false;

  /// Bỏ cuộc vì lỗi mạng / quá hạn chờ.
  bool failed = false;

  bool get live => !done && !failed;

  /// Không nạp thêm được và đệm đã rút sạch.
  bool get drained => !live && buffer.isEmpty;

  void reset() {
    buffer.clear();
    page = 1;
    done = false;
    failed = false;
  }
}

/// Tình hình một lượt gom đa nguồn.
class FeedScope {
  /// Số nguồn tham gia lượt gom này.
  final int total;

  /// Số nguồn đã bỏ cuộc (lỗi mạng hoặc quá hạn chờ).
  final int failed;

  const FeedScope({required this.total, required this.failed});

  /// Số nguồn còn trả được dữ liệu.
  int get live => total - failed;

  /// Có nguồn nào đang hỏng không — trang chủ treo cảnh báo bấm-để-thử-lại.
  bool get degraded => failed > 0;
}
