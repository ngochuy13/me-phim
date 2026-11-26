import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:me_phim/models/category.dart';
import 'package:me_phim/services/api_types.dart';
import 'package:me_phim/services/sources/ophim/ophim_backend.dart';

/// Đọc fixture JSON thật đã probe từ phimapi.com (bước 1).
Map<String, dynamic> _fixture(String name) =>
    json.decode(File('test/fixtures/ophim/$name.json').readAsStringSync())
        as Map<String, dynamic>;

/// Dựng backend với MockClient trả về theo đường dẫn + query khớp fixture.
OphimBackend _backend(Map<String, dynamic> Function(Uri) respond) =>
    OphimBackend(
      client: MockClient((req) async {
        return http.Response(
          json.encode(respond(req.url)),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );

/// MockClient gọi thẳng getter GET nên mọi request đều qua đây — trả theo cấu
/// hình JSON đầu vào (không phụ thuộc URL) để test URL qua spy riêng.
OphimBackend _staticBackend(Map<String, dynamic> body) => _backend((_) => body);

void main() {
  group('OphimBackend endpoint', () {
    test('danh sách: gọi đúng URL + parse đúng trường', () async {
      final list = _fixture('list');
      Uri? called;
      final backend = _backend((u) {
        called = u;
        return list;
      });

      final movies = await backend.fetchMovies(
        filter: const MovieFilter(),
        page: 1,
      );

      expect(called!.path, '/v1/api/danh-sach/phim-moi');
      expect(called!.queryParameters['page'], '1');
      expect(called!.queryParameters['limit'], '24');

      expect(movies, isNotEmpty);
      final first = movies.first;
      // id = slug — vì endpoint chi tiết/tập nhận slug, không nhận _id hex.
      expect(first.id, 'tang-phong');
      expect(first.slug, 'tang-phong');
      expect(first.title, 'Tàng Phong');
      expect(first.slug, 'tang-phong');
      expect(
        first.poster,
        'https://phimimg.com/uploads/movies/20260819/tang-phong-poster.webp',
      );
      expect(
        first.backdrop,
        'https://phimimg.com/uploads/movies/20260819/tang-phong-poster.webp',
      );
      expect(first.type, 2); // 'series'
      expect(first.genres, contains('Hình Sự'));
      expect(first.countries, contains('Trung Quốc'));
      expect(first.episodeCurrent, 22); // 'Tập 22'
      backend.dispose();
    });

    test('tìm kiếm: keyword + parse, không bắt buộc trang', () async {
      final search = _fixture('search');
      Uri? called;
      final backend = _backend((u) {
        called = u;
        return search;
      });

      final movies = await backend.searchMovies('tang', page: 1);

      expect(called!.path, '/v1/api/tim-kiem');
      expect(called!.queryParameters['keyword'], 'tang');
      expect(movies, isNotEmpty);
      expect(movies.first.title, 'Tàng Phong');
      backend.dispose();
    });

    test('chi tiết: parse data.item, épisodes kèm link m3u8', () async {
      final detail = _fixture('detail');
      final backend = _staticBackend(detail);

      final movie = await backend.fetchMovieDetail('tang-phong');
      expect(movie.id, 'tang-phong');
      expect(movie.title, 'Tàng Phong');
      expect(movie.originTitle, 'Cang Feng');
      expect(movie.episodeTotal, 23);
      expect(movie.description, isNotEmpty);
      // Nội dung HTML `<p>` được làm sạch -> không còn thẻ.
      expect(movie.description.contains('<'), isFalse);

      final eps = await backend.fetchEpisodes('tang-phong');
      expect(eps, isNotEmpty);
      final firstEp = eps.first;
      expect(firstEp.index, 1);
      expect(firstEp.name, 'Tập 01');
      expect(firstEp.serverName, 'Vietsub');
      expect(firstEp.streamUrl, startsWith('https://'));
      expect(firstEp.movieId, 'tang-phong');
      expect(firstEp.streamUrl, isNotNull);
      backend.dispose();
    });

    test('resolveStream truyền thẳng link đã bọc sẵn', () async {
      final backend = _staticBackend(_fixture('detail'));
      final eps = await backend.fetchEpisodes('tang-phong');
      final resolved = await backend.resolveStream(eps.first);
      expect(resolved.streamUrl, eps.first.streamUrl);
      backend.dispose();
    });

    test('lọc thể loại -> path the-loai/{slug}', () async {
      final list = _fixture('list');
      Uri? called;
      final backend = _backend((u) {
        called = u;
        return list;
      });

      await backend.fetchMovies(
        filter: const MovieFilter(
          // `_id` thật của OPhim là hash — đường dẫn phải dùng slug.
          category: Category(
            id: '2fb53017b3be83cd754a08adab3e916c',
            name: 'Hình Sự',
            slug: 'hinh-su',
          ),
        ),
      );
      expect(called!.path, '/v1/api/the-loai/hinh-su');
      backend.dispose();
    });

    test('lọc quốc gia -> path quoc-gia/{slug}', () async {
      final list = _fixture('list');
      Uri? called;
      final backend = _backend((u) {
        called = u;
        return list;
      });
      await backend.fetchMovies(
        filter: const MovieFilter(
          country: Category(
            id: 'f6ce1ae8b39af9d38d653b8a0890adb8',
            name: 'Trung Quốc',
            slug: 'trung-quoc',
          ),
        ),
      );
      expect(called!.path, '/v1/api/quoc-gia/trung-quoc');
      backend.dispose();
    });

    test('sort xem nhiều -> sort_field=view', () async {
      final list = _fixture('list');
      Uri? called;
      final backend = _backend((u) {
        called = u;
        return list;
      });
      await backend.fetchMovies(
        filter: const MovieFilter(sort: SortOption.mostViewed),
      );
      expect(called!.queryParameters['sort_field'], 'view');
      backend.dispose();
    });

    test('list rỗng không ném lỗi', () async {
      final empty = _fixture('empty');
      final backend = _staticBackend(empty);
      final movies = await backend.fetchMovies(
        filter: const MovieFilter(),
        page: 1,
      );
      expect(movies, isEmpty);
      backend.dispose();
    });

    test('thể loại + quốc gia parse ra Category', () async {
      final backend = _staticBackend(_fixture('categories'));
      final cats = await backend.fetchCategories();
      expect(cats, isNotEmpty);
      expect(cats.first.name, isNotEmpty);
      expect(cats.first.id, isNotEmpty);
      expect(cats.first.slug, isNotEmpty);
      backend.dispose();
    });
  });
}
