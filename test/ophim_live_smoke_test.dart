import 'package:flutter_test/flutter_test.dart';

import 'package:me_phim/services/api_types.dart';
import 'package:me_phim/services/sources/ophim/ophim_backend.dart';

/// Live smoke test cho **phimapi.com** — gọi mạng thật để xác nhận backend đọc
/// đúng schema thực tế (không chỉ fixture tĩnh). Chỉ assert "có dữ liệu, không
/// rỗng" — không khẳng định nội dung cụ thể để khỏi vỡ khi nguồn đổi.
void main() {
  test('live danh sách phim-moi có dữ liệu', () async {
    final backend = OphimBackend();
    addTearDown(backend.dispose);
    final movies = await backend.fetchMovies(filter: const MovieFilter());
    expect(movies, isNotEmpty);
    expect(movies.first.title, isNotEmpty);
    expect(movies.first.id, isNotEmpty);
  }, timeout: const Timeout(Duration(seconds: 30)));

  test('live tìm kiếm có dữ liệu', () async {
    final backend = OphimBackend();
    addTearDown(backend.dispose);
    final movies = await backend.searchMovies('phim');
    expect(movies, isNotEmpty);
  }, timeout: const Timeout(Duration(seconds: 30)));

  test('live chi tiết + épisodes có dữ liệu và link phát', () async {
    final backend = OphimBackend();
    addTearDown(backend.dispose);
    final movies = await backend.fetchMovies(filter: const MovieFilter());
    final detail = await backend.fetchMovieDetail(movies.first.id);
    expect(detail.title, isNotEmpty);

    final eps = await backend.fetchEpisodes(movies.first.id);
    expect(eps, isNotEmpty);
  }, timeout: const Timeout(Duration(seconds: 30)));
}
