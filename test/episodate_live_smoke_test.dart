import 'package:flutter_test/flutter_test.dart';

import 'package:me_phim/services/api_types.dart';
import 'package:me_phim/services/sources/episodate/episodate_backend.dart';

/// Live smoke test cho **episodate.com** — gọi mạng thật để xác nhận backend đọc
/// đúng schema thực tế (không chỉ fixture tĩnh). Chỉ assert "có dữ liệu, không
/// rỗng"; không cần key nên vài request trong test là ổn.
void main() {
  test('live most-popular có dữ liệu', () async {
    final backend = EpisodateBackend();
    addTearDown(backend.dispose);
    final movies = await backend.fetchMovies(filter: const MovieFilter());
    expect(movies, isNotEmpty);
    expect(movies.first.title, isNotEmpty);
    expect(movies.first.id, isNotEmpty);
  }, timeout: const Timeout(Duration(seconds: 30)));

  test('live tìm kiếm có dữ liệu', () async {
    final backend = EpisodateBackend();
    addTearDown(backend.dispose);
    final movies = await backend.searchMovies('breaking bad');
    expect(movies, isNotEmpty);
  }, timeout: const Timeout(Duration(seconds: 30)));

  test('live chi tiết theo permalink có metadata', () async {
    final backend = EpisodateBackend();
    addTearDown(backend.dispose);
    final movies = await backend.searchMovies('breaking bad');
    final detail = await backend.fetchMovieDetail(movies.first.id);
    expect(detail.title, isNotEmpty);
    expect(detail.description, isNotEmpty);
  }, timeout: const Timeout(Duration(seconds: 30)));
}
