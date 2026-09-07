import 'package:flutter_test/flutter_test.dart';

import 'package:me_phim/services/api_types.dart';
import 'package:me_phim/services/sources/tvmaze/tvmaze_backend.dart';

/// Live smoke test cho **tvmaze.com** — gọi mạng thật để xác nhận backend đọc
/// đúng schema thực tế (không chỉ fixture tĩnh). Chỉ assert "có dữ liệu, không
/// rỗng"; không cần key nên 2-3 request là ổn.
void main() {
  test('live shows index có dữ liệu', () async {
    final backend = TvmazeBackend();
    addTearDown(backend.dispose);
    final movies = await backend.fetchMovies(filter: const MovieFilter());
    expect(movies, isNotEmpty);
    expect(movies.first.title, isNotEmpty);
    expect(movies.first.id, isNotEmpty);
  }, timeout: const Timeout(Duration(seconds: 30)));

  test('live search có dữ liệu', () async {
    final backend = TvmazeBackend();
    addTearDown(backend.dispose);
    final movies = await backend.searchMovies('breaking bad');
    expect(movies, isNotEmpty);
    expect(movies.first.title, 'Breaking Bad');
  }, timeout: const Timeout(Duration(seconds: 30)));
}
