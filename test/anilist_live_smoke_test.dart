import 'package:flutter_test/flutter_test.dart';

import 'package:me_phim/services/sources/anilist/anilist_backend.dart';

/// Live smoke test cho **graphql.anilist.co** — gọi mạng thật xác nhận backend
/// đọc đúng schema GraphQL thực tế (không chỉ fixture tĩnh). Chỉ assert "có dữ
/// liệu, không rỗng". AniList rate-limit ~90/phút nên **gọi ít, mỗi test một
/// request duy nhất** (không phân trang) cho nhẹ nhàng.
void main() {
  test('live tìm kiếm anime có dữ liệu', () async {
    final backend = AnilistBackend();
    addTearDown(backend.dispose);
    final movies = await backend.searchMovies('death note');
    expect(movies, isNotEmpty);
    expect(movies.first.title, isNotEmpty);
    expect(movies.first.id, isNotEmpty);
  }, timeout: const Timeout(Duration(seconds: 30)));

  test('live chi tiết theo id anime có metadata', () async {
    final backend = AnilistBackend();
    addTearDown(backend.dispose);
    final movie = await backend.fetchMovieDetail('20'); // NARUTO
    expect(movie.title, isNotEmpty);
    expect(movie.description, isNotEmpty);
    expect(movie.year, greaterThan(0));
  }, timeout: const Timeout(Duration(seconds: 30)));
}
