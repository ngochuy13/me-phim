import 'package:flutter_test/flutter_test.dart';

import 'package:me_phim/services/api_types.dart';
import 'package:me_phim/services/sources/cinemeta/cinemeta_backend.dart';

/// Live smoke test cho **v3-cinemeta.strem.io** — gọi mạng thật để xác nhận
/// backend đọc đúng schema thực tế (không chỉ fixture tĩnh), gồm cả redirect 307
/// sang tên miền phụ. Chỉ assert "có dữ liệu, không rỗng". Không cần key.
void main() {
  test('live catalog (fetchMovies) có dữ liệu', () async {
    final backend = CinemetaBackend();
    addTearDown(backend.dispose);
    final movies = await backend.fetchMovies(filter: const MovieFilter());
    expect(movies, isNotEmpty);
    expect(movies.first.title, isNotEmpty);
    expect(movies.first.id, startsWith('tt'));
  }, timeout: const Timeout(Duration(seconds: 30)));

  test('live tìm kiếm có dữ liệu', () async {
    final backend = CinemetaBackend();
    addTearDown(backend.dispose);
    final movies = await backend.searchMovies('inception');
    expect(movies, isNotEmpty);
    expect(movies.first.title, isNotEmpty);
  }, timeout: const Timeout(Duration(seconds: 30)));

  test('live chi tiết theo id IMDb có metadata', () async {
    final backend = CinemetaBackend();
    addTearDown(backend.dispose);
    final movie = await backend.fetchMovieDetail('tt0120338');
    expect(movie.title, isNotEmpty);
    expect(movie.description, isNotEmpty);
  }, timeout: const Timeout(Duration(seconds: 30)));
}
