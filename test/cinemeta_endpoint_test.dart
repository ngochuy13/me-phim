import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:me_phim/models/episode.dart';
import 'package:me_phim/services/api_types.dart';
import 'package:me_phim/services/source/source_capabilities.dart';
import 'package:me_phim/services/sources/cinemeta/cinemeta_backend.dart';

/// Đọc fixture JSON thật đã probe từ v3-cinemeta.strem.io (bước 1).
Map<String, dynamic> _fixture(String name) =>
    json.decode(File('test/fixtures/cinemeta/$name.json').readAsStringSync())
        as Map<String, dynamic>;

/// Dựng backend với MockClient trả về theo cấu hình JSON (không phụ thuộc URL);
/// spy riêng để khẳng định URL/query đúng.
CinemetaBackend _backend({
  required Map<String, dynamic> body,
  void Function(Uri)? onUrl,
}) => CinemetaBackend(
  client: MockClient((req) async {
    onUrl?.call(req.url);
    return http.Response(
      json.encode(body),
      200,
      headers: {'content-type': 'application/json'},
    );
  }),
);

void main() {
  group('CinemetaBackend endpoint', () {
    test(
      'fetchMovies (catalog top): gọi đúng URL + parse ra Movie bằng id IMDb',
      () async {
        final feed = _fixture('catalog_movie');
        Uri? called;
        final backend = _backend(body: feed, onUrl: (u) => called = u);

        final movies = await backend.fetchMovies(
          filter: const MovieFilter(),
          page: 1,
        );

        expect(called!.host, 'v3-cinemeta.strem.io');
        expect(called!.path, '/catalog/movie/top.json');

        expect(movies, isNotEmpty);
        // id IMDb `tt...` make cho cả id lẫn slug (khoá mở chi tiết).
        final first = movies.first;
        expect(first.id, startsWith('tt'));
        expect(first.slug, first.id);
        expect(first.title, 'The Whisper Man');
        expect(first.year, 2026);
        expect(first.type, 1); // movie -> phim lẻ
        expect(first.genres, contains('Crime'));
        // catalog meta có `background` -> dùng làm nền header.
        expect(first.backdrop, startsWith('https://'));
        backend.dispose();
      },
    );

    test('search: gọi đúng URL (?search=) + parse kết quả', () async {
      final search = _fixture('search_movie');
      Uri? called;
      final backend = _backend(body: search, onUrl: (u) => called = u);

      final movies = await backend.searchMovies('inception', page: 1);

      expect(called!.path, '/catalog/movie/top/search=inception.json');
      expect(movies, isNotEmpty);
      expect(movies.first.id, 'tt1375666');
      expect(movies.first.title, 'Inception');
      expect(movies.first.type, 1);
      backend.dispose();
    });

    test(
      'chi tiết phim lẻ: thử series trả {} -> fallback movie, parse đủ metadata',
      () async {
        // Giả lập: series/{id} trả {} (phim lẻ), movie/{id} trả chi tiết.
        var seriesCalled = false;
        final backend = CinemetaBackend(
          client: MockClient((req) async {
            if (req.url.path.contains('/series/')) {
              seriesCalled = true;
              return http.Response(
                '{}',
                200,
                headers: {'content-type': 'application/json'},
              );
            }
            return http.Response(
              json.encode(_fixture('detail_movie')),
              200,
              headers: {'content-type': 'application/json'},
            );
          }),
        );

        final movie = await backend.fetchMovieDetail('tt0120338');

        expect(seriesCalled, isTrue);
        expect(movie.id, 'tt0120338');
        expect(movie.title, 'Titanic');
        expect(movie.type, 1);
        expect(movie.genres, contains('Romance'));
        expect(movie.countries, contains('Mexico'));
        expect(movie.description, contains('seventeen-year-old aristocrat'));
        // imdbRating "8.0" -> nhãn điểm "★ 8.0".
        expect(movie.status, contains('8.0'));
        backend.dispose();
      },
    );

    test(
      'chi tiết phim bộ: series/{id} trả videos[] metadata -> parse type 2',
      () async {
        Uri? called;
        final backend = _backend(
          body: _fixture('detail_series'),
          onUrl: (u) => called = u,
        );

        final movie = await backend.fetchMovieDetail('tt0903747');

        expect(called!.path, '/meta/series/tt0903747.json');
        expect(movie.id, 'tt0903747');
        expect(movie.title, 'Breaking Bad');
        expect(movie.type, 2); // series -> phim bộ
        // imdbRating "9.5" -> nhãn điểm "★ 9.5" (model dùng status = điểm).
        expect(movie.status, contains('9.5'));
        expect(movie.episodeTotal, 3); // fixture cắt còn 3 tập
        backend.dispose();
      },
    );

    test(
      'chi tiết id lạ (cả series/movie đều {}) -> Movie.unknown, không ném',
      () async {
        final backend = _backend(body: _fixture('empty'));
        final movie = await backend.fetchMovieDetail('tt0000000');
        expect(movie.title, isEmpty);
        backend.dispose();
      },
    );

    test(
      'episodes/streams: trả rỗng (metadata-only, không bao giờ nổ)',
      () async {
        final backend = _backend(body: _fixture('detail_series'));
        final eps = await backend.fetchEpisodes('tt0903747');
        expect(eps, isEmpty);
        final resolved = await backend.resolveStream(
          const Episode(movieId: 'tt0903747', season: 1, index: 1, name: 'x'),
        );
        // resolveStream trả về chính tập đó — không có streamUrl.
        expect(resolved.streamUrl, isNull);
        backend.dispose();
      },
    );

    test('categories/countries trả rỗng (không có endpoint)', () async {
      final backend = _backend(body: _fixture('catalog_movie'));
      expect(await backend.fetchCategories(), isEmpty);
      expect(await backend.fetchCountries(), isEmpty);
      backend.dispose();
    });

    test(
      'search rỗng ({} / metas rỗng) -> trả rỗng và không ném lỗi',
      () async {
        final backend = _backend(body: _fixture('empty'));
        final movies = await backend.searchMovies('zz');
        expect(movies, isEmpty);
        backend.dispose();
      },
    );

    test('search từ khoá rỗng -> trả rỗng ngay, không gọi mạng', () async {
      var called = false;
      final backend = _backend(
        body: _fixture('empty'),
        onUrl: (_) {
          called = true;
        },
      );
      expect(await backend.searchMovies('   '), isEmpty);
      expect(called, isFalse);
      backend.dispose();
    });
  });

  group('capabilities', () {
    test('cinemeta: streams=false, hasSeries=true, các filter=false', () {
      final c = kCinemetaSource.capabilities;
      expect(c.streams, isFalse);
      expect(c.search, isTrue);
      // Meta series expose videos[] metadata -> có phim bộ thật, nhưng không phát.
      expect(c.hasSeries, isTrue);
      expect(c.categoryFilter, isFalse);
      expect(c.countryFilter, isFalse);
      expect(c.yearFilter, isFalse);
      expect(c.typeFilter, isFalse);
      expect(c.dubVi, isFalse);
      expect(c.subtitleVi, isFalse);
      // Sort chỉ 1 mục -> Home ẩn menu sắp xếp.
      expect(c.sorts.length, 1);
      // streams mặc định vẫn true — mamphim/ophim không regress.
      expect(const SourceCapabilities().streams, isTrue);
    });
  });
}
