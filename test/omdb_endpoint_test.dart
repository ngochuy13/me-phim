import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:me_phim/models/episode.dart';
import 'package:me_phim/services/api_types.dart';
import 'package:me_phim/services/source/source_capabilities.dart';
import 'package:me_phim/services/sources/omdb/omdb_backend.dart';

/// Đọc fixture JSON thật đã probe từ omdbapi.com (bước 1).
Map<String, dynamic> _fixture(String name) =>
    json.decode(File('test/fixtures/omdb/$name.json').readAsStringSync())
        as Map<String, dynamic>;

/// Dựng backend với MockClient trả về theo cấu hình JSON (không phụ thuộc URL);
/// spy riêng để khẳng định URL/query đúng.
OmdbBackend _backend({
  required Map<String, dynamic> body,
  void Function(Uri)? onUrl,
}) => OmdbBackend(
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
  group('OmdbBackend endpoint', () {
    test(
      'search: gọi đúng URL (apikey+s) + parse ra Movie có imdbID/ảnh',
      () async {
        final search = _fixture('search');
        Uri? called;
        final backend = _backend(body: search, onUrl: (u) => called = u);

        final movies = await backend.searchMovies('Inception', page: 1);

        expect(called!.host, 'www.omdbapi.com');
        expect(called!.queryParameters['apikey'], 'trilogy');
        expect(called!.queryParameters['s'], 'Inception');
        expect(called!.queryParameters['page'], '1');

        expect(movies, isNotEmpty);
        final first = movies.first;
        expect(first.id, 'tt1375666');
        expect(first.title, 'Inception');
        expect(first.year, 2010);
        // Search trả 5 trường — poster IMDb kèm ảnh thật.
        expect(first.poster, startsWith('https://m.media-amazon.com'));
        backend.dispose();
      },
    );

    test('fetchMovies (feed) gọi từ khoá mặc định, không ném lỗi', () async {
      Uri? called;
      final backend = _backend(
        body: _fixture('search'),
        onUrl: (u) => called = u,
      );
      final movies = await backend.fetchMovies(
        filter: const MovieFilter(),
        page: 1,
      );
      expect(called!.queryParameters['s'], isNotEmpty);
      expect(movies, isNotEmpty);
      backend.dispose();
    });

    test(
      'chi tiết: parse metadata (title/plot/genre/country/imdbRating)',
      () async {
        final backend = _backend(body: _fixture('detail'));
        final movie = await backend.fetchMovieDetail('tt1375666');

        expect(movie.id, 'tt1375666');
        expect(movie.title, 'Inception');
        // Phim lẻ -> type 1, không phải bộ.
        expect(movie.type, 1);
        expect(movie.episodeTotal, 0);
        expect(movie.poster, startsWith('https://m.media-amazon.com'));
        // backdrop dùng chung poster — header nền không trống.
        expect(movie.backdrop, isNotEmpty);
        expect(movie.genres, contains('Sci-Fi'));
        expect(movie.countries, contains('United States'));
        expect(movie.description, isNotEmpty);
        // imdbRating "8.8" -> nhãn "★ 8.8".
        expect(movie.status, contains('8.8'));
        backend.dispose();
      },
    );

    test(
      'episodes/streams: trả rỗng (metadata-only, không bao giờ nổ)',
      () async {
        final backend = _backend(body: _fixture('detail'));
        final eps = await backend.fetchEpisodes('tt1375666');
        expect(eps, isEmpty);
        final resolved = await backend.resolveStream(
          const Episode(movieId: 'tt1375666', season: 1, index: 1, name: 'x'),
        );
        // resolveStream trả về chính tập đó — không có streamUrl.
        expect(resolved.streamUrl, isNull);
        backend.dispose();
      },
    );

    test('categories/countries trả rỗng (không có endpoint)', () async {
      final backend = _backend(body: _fixture('detail'));
      expect(await backend.fetchCategories(), isEmpty);
      expect(await backend.fetchCountries(), isEmpty);
      backend.dispose();
    });

    test('Search rỗng / Response False -> trả rỗng và không ném lỗi', () async {
      final backend = _backend(body: _fixture('empty'));
      final movies = await backend.searchMovies('aa');
      expect(movies, isEmpty);
      backend.dispose();
    });
  });

  group('capabilities', () {
    test(
      'omdb: streams=false còn default vẫn true (mamphim/ophim không regress)',
      () {
        expect(kOmdbSource.capabilities.streams, isFalse);
        expect(kOmdbSource.capabilities.search, isTrue);
        expect(kOmdbSource.capabilities.categoryFilter, isFalse);
        expect(kOmdbSource.capabilities.countryFilter, isFalse);
        expect(kOmdbSource.capabilities.dubVi, isFalse);
        expect(kOmdbSource.capabilities.subtitleVi, isFalse);
        // Sort chỉ 1 mục -> Home ẩn menu sắp xếp.
        expect(kOmdbSource.capabilities.sorts.length, 1);
        // Các nguồn phim cũ giữ nguyên hành vi: mặc định có streams.
        const defaults = SourceCapabilities();
        expect(defaults.streams, isTrue);
      },
    );
  });
}
