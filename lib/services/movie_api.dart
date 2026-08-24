import 'package:flutter/foundation.dart' show ValueListenable;

import '../models/category.dart';
import '../models/episode.dart';
import '../models/movie.dart';
import 'api_types.dart';
import 'app_log.dart';
import 'movie_backend.dart';
import 'source/movie_source.dart';
import 'source/source_capabilities.dart';
import 'source/source_registry.dart';

export 'api_types.dart';
export 'source/movie_source.dart';
export 'source/source_capabilities.dart';
export 'source/source_registry.dart';

/// Facade nguồn phim: giữ nguồn đang chọn và chuyển tiếp mọi lời gọi tới
/// [MovieBackend] của nó. Toàn bộ UI chỉ nói chuyện với lớp này.
class MovieApi {
  MovieApi({MovieSource? source})
    : _source = source ?? SourceRegistry.fallback {
    _impl = _build(_source);
  }

  MovieSource _source;
  late MovieBackend _impl;

  /// Gọi khi đổi nguồn -> lớp UI dựng lại danh sách theo nguồn mới.
  void Function()? onSourceChanged;

  MovieSource get source => _source;

  /// Toàn bộ nguồn đăng ký — UI (tab Nguồn) render danh sách theo đây.
  List<MovieSource> get sources => SourceRegistry.all;

  /// Tra nguồn theo id đã lưu; id lạ -> null để UI bỏ qua.
  MovieSource? sourceById(String id) {
    for (final s in SourceRegistry.all) {
      if (s.id == id) return s;
    }
    return null;
  }

  /// Nguồn hiện tại làm được những gì — UI ẩn/hiện điều khiển theo đây.
  SourceCapabilities get can => _source.capabilities;

  /// Nguồn hiện tại còn sống không — UI dùng để cảnh báo "nguồn đang lỗi".
  /// Đổi nguồn là backend mới build lại -> cờ tự về `true`.
  ValueListenable<bool> get sourceHealthy => _impl.healthy;

  MovieBackend _build(MovieSource s) => s.build();

  /// Đổi nguồn: giải phóng client cũ, dựng client mới.
  void switchSource(MovieSource s) {
    if (s == _source) return;
    _impl.dispose();
    _source = s;
    _impl = _build(s);
    AppLog.instance.info(
      'Nguồn',
      'Chuyển sang "${s.label}" (${s.host})',
    );
    onSourceChanged?.call();
  }

  // ----- Chuyển tiếp API -----

  Future<List<Movie>> fetchMovies({
    required MovieFilter filter,
    int page = 1,
  }) => _impl.fetchMovies(filter: filter, page: page);

  Future<List<Movie>> searchMovies(String keyword, {int page = 1}) =>
      _impl.searchMovies(keyword, page: page);

  Future<Movie> fetchMovieDetail(String id) => _impl.fetchMovieDetail(id);

  Future<List<Episode>> fetchEpisodes(String movieId) =>
      _impl.fetchEpisodes(movieId);

  Future<Episode> resolveStream(Episode episode) =>
      _impl.resolveStream(episode);

  Future<List<Category>> fetchCategories() => _impl.fetchCategories();

  Future<List<Category>> fetchCountries() => _impl.fetchCountries();

  void dispose() {
    _impl.dispose();
  }
}
