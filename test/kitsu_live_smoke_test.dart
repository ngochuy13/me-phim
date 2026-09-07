import 'package:flutter_test/flutter_test.dart';

import 'package:me_phim/services/sources/kitsu/kitsu_backend.dart';

/// Live smoke test cho **kitsu.io/api/edge** — gọi mạng thật xác nhận backend
/// đọc đúng schema JSON:API thực tế (không chỉ fixture tĩnh). Chỉ assert "có dữ
/// liệu, không rỗng". Không cần key, nhưng Kitsu rate-limit chặt nên **gọi ít,
/// mỗi test một request duy nhất** (không phân trang) cho nhẹ nhàng.
void main() {
  test('live tìm kiếm anime có dữ liệu', () async {
    final backend = KitsuBackend();
    addTearDown(backend.dispose);
    final movies = await backend.searchMovies('death note');
    expect(movies, isNotEmpty);
    expect(movies.first.title, isNotEmpty);
    expect(movies.first.id, isNotEmpty);
  }, timeout: const Timeout(Duration(seconds: 30)));

  test('live chi tiết theo id anime có metadata', () async {
    final backend = KitsuBackend();
    addTearDown(backend.dispose);
    final movie = await backend.fetchMovieDetail('1376'); // Death Note
    expect(movie.title, isNotEmpty);
    expect(movie.description, isNotEmpty);
  }, timeout: const Timeout(Duration(seconds: 30)));
}
