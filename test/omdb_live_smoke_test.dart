import 'package:flutter_test/flutter_test.dart';

import 'package:me_phim/services/sources/omdb/omdb_backend.dart';

/// Live smoke test cho **omdbapi.com** — gọi mạng thật để xác nhận backend đọc
/// đúng schema thực tế (không chỉ fixture tĩnh). Chỉ assert "có dữ liệu, không
/// rỗng"; OMDb free key 1000 req/ngày nên vài request trong test là ổn.
void main() {
  test('live tìm kiếm có dữ liệu', () async {
    final backend = OmdbBackend();
    addTearDown(backend.dispose);
    final movies = await backend.searchMovies('Inception');
    expect(movies, isNotEmpty);
    expect(movies.first.title, isNotEmpty);
    expect(movies.first.id, startsWith('tt'));
  }, timeout: const Timeout(Duration(seconds: 30)));

  test('live chi tiết theo imdbID có metadata', () async {
    final backend = OmdbBackend();
    addTearDown(backend.dispose);
    final movies = await backend.searchMovies('Inception');
    final detail = await backend.fetchMovieDetail(movies.first.id);
    expect(detail.title, isNotEmpty);
    expect(detail.description, isNotEmpty);
  }, timeout: const Timeout(Duration(seconds: 30)));
}
