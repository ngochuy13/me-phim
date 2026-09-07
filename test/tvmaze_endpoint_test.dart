import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:me_phim/models/episode.dart';
import 'package:me_phim/services/api_types.dart';
import 'package:me_phim/services/source/source_capabilities.dart';
import 'package:me_phim/services/sources/tvmaze/tvmaze_backend.dart';

/// Đọc fixture JSON thật đã probe từ api.tvmaze.com (bước 1).
dynamic _fixture(String name) =>
    json.decode(File('test/fixtures/tvmaze/$name.json').readAsStringSync());

TvmazeBackend _backend({
  required dynamic body,
  void Function(Uri)? onUrl,
}) => TvmazeBackend(
  client: MockClient((req) async {
    onUrl?.call(req.url);
    // Body là mảng JSON (fed/search/episodes) hoặc object (detail) — decode lại
    // để trả đúng kiểu byte như thật (http.Response mã hoá chuỗi qua latin-1).
    return http.Response.bytes(
      utf8.encode(json.encode(body)),
      200,
      headers: {'content-type': 'application/json'},
    );
  }),
);

void main() {
  group('TvmazeBackend endpoint', () {
    test(
      'fetchMovies (shows index): đúng URL page-0 + parse Movie bởi id số',
      () async {
        final feed = _fixture('shows0');
        Uri? called;
        final backend = _backend(body: feed, onUrl: (u) => called = u);

        final movies = await backend.fetchMovies(
          filter: const MovieFilter(),
          page: 1,
        );

        expect(called!.host, 'api.tvmaze.com');
        expect(called!.path, '/shows');
        // TVmaze đếm page từ 0 — page 1 của app = page 0 của nguồn.
        expect(called!.queryParameters, containsPair('page', '0'));

        expect(movies, isNotEmpty);
        final first = movies.first;
        // id số TVmaze -> chuỗi, khoá mở chi tiết.
        expect(first.id, '1');
        expect(first.slug, first.id);
        expect(first.title, 'Under the Dome');
        expect(first.year, 2013); // premiered -> năm
        expect(first.type, 2); // TVmaze chỉ có phim bộ/TV
        expect(first.genres, contains('Drama'));
        expect(first.poster, startsWith('https://'));
        // summary HTML -> đã bỏ thẻ, còn chữ thật.
        expect(
          first.description,
          contains('sealed off from the rest of the world'),
        );
        backend.dispose();
      },
    );

    test('fetchMovies phân trang: page 2 -> page=1 của nguồn', () async {
      Uri? called;
      final backend = _backend(
        body: _fixture('shows0'),
        onUrl: (u) => called = u,
      );
      await backend.fetchMovies(filter: const MovieFilter(), page: 2);
      expect(called!.queryParameters, containsPair('page', '1'));
      backend.dispose();
    });

    test('search: `/search/shows?q=` + bóc layer `{score, show}`', () async {
      final search = _fixture('search');
      Uri? called;
      final backend = _backend(body: search, onUrl: (u) => called = u);

      final movies = await backend.searchMovies('breaking', page: 1);

      expect(called!.path, '/search/shows');
      expect(called!.queryParameters, containsPair('q', 'breaking'));
      expect(movies, isNotEmpty);
      // show nằm dưới `show` — id phải là id show (169) chứ không phải id phần tử.
      expect(movies.first.id, '169');
      expect(movies.first.title, 'Breaking Bad');
      expect(movies.first.type, 2);
      // search show cũng có đủ metadata (giống feed).
      expect(movies.first.genres, contains('Crime'));
      backend.dispose();
    });

    test(
      'chi tiết theo id số: parse đủ metadata (điểm/network/mô tả)',
      () async {
        final detail = _fixture('detail');
        Uri? called;
        final backend = _backend(body: detail, onUrl: (u) => called = u);

        final movie = await backend.fetchMovieDetail('1');

        expect(called!.path, '/shows/1');
        expect(movie.id, '1');
        expect(movie.title, 'Under the Dome');
        // rating.average 6.6 -> nhãn "★ 6.6".
        expect(movie.status, contains('6.6'));
        // network.name -> countries (thẻ hiển thị).
        expect(movie.countries, contains('CBS'));
        expect(movie.genres, contains('Science-Fiction'));
        expect(movie.description, contains('enormous transparent dome'));
        backend.dispose();
      },
    );

    test('chi tiết id lạ (body rỗng) -> Movie.unknown, không ném', () async {
      final backend = _backend(body: const []);
      final movie = await backend.fetchMovieDetail('999999');
      expect(movie.title, isEmpty);
      backend.dispose();
    });

    test(
      'fetchEpisodes trả metadata tập thật (mùa/số/tên) từ /episodes',
      () async {
        final eps = _fixture('episodes');
        Uri? called;
        final backend = _backend(body: eps, onUrl: (u) => called = u);

        final episodes = await backend.fetchEpisodes('1');

        expect(called!.path, '/shows/1/episodes');
        expect(episodes, isNotEmpty);
        final first = episodes.first;
        expect(first.season, 1);
        expect(first.index, 1);
        expect(first.name, 'Pilot');
        expect(first.id, '1'); // id tập TVmaze dùng làm id tập.
        // Không bao giờ có link phát trong metadata tập của TVmaze.
        expect(first.streamUrl, isNull);
        backend.dispose();
      },
    );

    test(
      'resolveStream trả về chính tập đó (metadata-only, không nổ)',
      () async {
        final backend = _backend(body: const []);
        final resolved = await backend.resolveStream(
          const Episode(movieId: '1', season: 1, index: 1, name: 'x'),
        );
        expect(resolved.streamUrl, isNull);
        expect(resolved.index, 1);
        backend.dispose();
      },
    );

    test('categories/countries trả rỗng (không có endpoint)', () async {
      final backend = _backend(body: const []);
      expect(await backend.fetchCategories(), isEmpty);
      expect(await backend.fetchCountries(), isEmpty);
      backend.dispose();
    });

    test('search rỗng (`[]`) -> trả rỗng, không ném', () async {
      final backend = _backend(body: _fixture('empty'));
      final movies = await backend.searchMovies('zzzznothing');
      expect(movies, isEmpty);
      backend.dispose();
    });

    test('search từ khoá rỗng -> trả rỗng ngay, không gọi mạng', () async {
      var called = false;
      final backend = _backend(
        body: const [],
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
    test('tvmaze: streams=false, hasSeries=true, filter=false', () {
      final c = kTvmazeSource.capabilities;
      expect(c.streams, isFalse);
      expect(c.search, isTrue);
      // /shows/{id}/episodes trả tập thật -> phim bộ hiện danh sách tập.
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
