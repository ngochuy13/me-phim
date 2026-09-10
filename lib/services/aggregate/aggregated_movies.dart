import '../movie_api.dart';
import 'multi_source_feed.dart';
import 'source_api_pool.dart';
import 'source_filter.dart';

/// Mặt tiền dựng dòng chảy phim **đa nguồn** cho từng màn hình.
///
/// Kho phim của app chia làm hai loại rõ rệt: **nguồn phát** (mamphim, ophim)
/// có link xem nhưng mô tả nghèo, và **nguồn metadata** (Jikan, Kitsu, AniList,
/// OMDb, TVMaze, Cinemeta, Episodate) có mô tả/ảnh/tổng số tập đầy đủ nhưng
/// không phát được. Gom cả hai rồi gộp bản trùng là cách duy nhất để thẻ vừa
/// đẹp vừa bấm-là-xem-được.
class AggregatedMovies {
  AggregatedMovies({
    required this.pool,
    required this.sources,
    required this.preferred,
  });

  final SourceApiPool pool;

  /// Các nguồn đang bật (`Prefs.activeSources`).
  final List<MovieSource> sources;

  /// Nguồn người dùng chọn ở tab Nguồn — ưu tiên làm bản đại diện của thẻ gộp,
  /// miễn là nó phát được.
  final MovieSource? preferred;

  static const _resolver = SourceFilterResolver();

  /// Danh sách phim của trang chủ.
  ///
  /// `requireStream: true` — phim mà **không nguồn nào** đang bật phát được thì
  /// không hiện ở đây. Một trang chủ đầy thẻ bấm vào rồi mới biết không xem
  /// được là tệ hơn một trang chủ ngắn.
  MultiSourceFeed listing(MovieFilter filter) => MultiSourceFeed(
    pool: pool,
    sources: sources,
    preferred: preferred,
    requireStream: true,
    // Chỉ sắp theo ngày khi đang xem "Mới cập nhật"; các kiểu sắp xếp khác
    // (phim mới, xem nhiều) mà bị đảo theo ngày là hỏng đúng thứ vừa chọn.
    sortByDate: filter.sort == SortOption.latest,
    load: (api, page) async {
      final resolved = await _resolver.resolve(api, filter);
      if (resolved == null) return null;
      return api.fetchMovies(filter: resolved, page: page);
    },
  );

  /// Tìm kiếm gom mọi nguồn đang bật có hỗ trợ tìm.
  ///
  /// `requireStream: false` — gõ đúng tên phim mà app bảo "không có" còn tệ hơn
  /// hiện ra một thẻ chưa xem được: ít nhất người dùng biết phim đó tồn tại và
  /// app đang thiếu nguồn phát.
  MultiSourceFeed search(String keyword) => MultiSourceFeed(
    pool: pool,
    sources: [
      for (final s in sources)
        if (s.capabilities.search) s,
    ],
    preferred: preferred,
    load: (api, page) => api.searchMovies(keyword, page: page),
  );
}
