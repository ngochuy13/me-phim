import 'package:flutter/foundation.dart' show ValueNotifier;

import '../models/category.dart';
import '../models/episode.dart';
import '../models/movie.dart';
import 'api_types.dart';

/// Hợp đồng chung của một nguồn phim — gom đúng những gì **ba màn chính** cần,
/// không hơn:
///
/// | Màn | Phương thức |
/// |-----|-------------|
/// | Phim mới (danh sách + lọc + tìm) | [fetchMovies], [searchMovies], [fetchCategories], [fetchCountries] |
/// | Chi tiết + tập | [fetchMovieDetail], [fetchEpisodes] |
/// | Player | [resolveStream] |
///
/// Nguồn mới chỉ cần: hiện thực lớp này, viết một `SourceMapper`, khai một
/// `MovieSource` rồi thêm vào `SourceRegistry.all`. Không đụng `models/` hay
/// `pages/` — khả năng nào không có thì tắt cờ trong `SourceCapabilities`.
abstract class MovieBackend {
  /// Trạng thái nguồn còn sống — `false` khi các request mạng liên tiếp không
  /// với tới được host. UI đọc cờ này để báo "nguồn đang lỗi". Đặt lại `true`
  /// ngay request đầu tiên thành công. Sống theo instance backend nên đổi nguồn
  /// (build client mới) là tự về `true`.
  final ValueNotifier<bool> healthy = ValueNotifier(true);

  Future<List<Movie>> fetchMovies({required MovieFilter filter, int page = 1});
  Future<List<Movie>> searchMovies(String keyword, {int page = 1});
  Future<Movie> fetchMovieDetail(String id);
  Future<List<Episode>> fetchEpisodes(String movieId);
  Future<Episode> resolveStream(Episode episode);
  Future<List<Category>> fetchCategories();
  Future<List<Category>> fetchCountries();
  void dispose();
}
