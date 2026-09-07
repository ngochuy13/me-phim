import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:me_phim/models/episode.dart';
import 'package:me_phim/services/api_types.dart';
import 'package:me_phim/services/source/source_capabilities.dart';
import 'package:me_phim/services/sources/kitsu/kitsu_backend.dart';

/// Đọc fixture JSON:API thật đã probe từ kitsu.io (bước 1).
Map<String, dynamic> _fixture(String name) =>
    json.decode(File('test/fixtures/kitsu/$name.json').readAsStringSync());

/// Dựng response JSON:API cho MockClient. Body qua `Response.bytes(utf8…)` —
/// `http.Response(String…)` mã hoá Latin-1 mặc định còn synopsis anime chứa ký
/// tự ngoài bảng đó (em-dash/ngoặc kép cong) -> nổ "Invalid argument".
http.Response _jsonResponse(Object body, {int status = 200}) =>
    http.Response.bytes(
      utf8.encode(json.encode(body)),
      status,
      headers: {'content-type': 'application/vnd.api+json'},
    );

/// Một backend với MockClient trả theo mục (không phụ thuộc URL); spy trên URI
/// để khẳng định URL/query đúng. Trả `429` cho status 429 để test unwrap.
KitsuBackend _backend({
  required Map<String, dynamic> body,
  void Function(Uri)? onUrl,
  int status = 200,
}) => KitsuBackend(
  client: MockClient((req) async {
    onUrl?.call(req.url);
    return _jsonResponse(status == 429 ? const {} : body, status: status);
  }),
);

void main() {
  group('KitsuBackend endpoint', () {
    test(
      'fetchMovies (discovery): đúng URL sort + header + parse movie bởi id số',
      () async {
        final feed = _fixture('discovery');
        Uri? called;
        http.BaseRequest? sent;
        final backend = KitsuBackend(
          client: MockClient((req) async {
            called = req.url;
            sent = req;
            return _jsonResponse(feed);
          }),
        );

        final movies = await backend.fetchMovies(
          filter: const MovieFilter(),
          page: 1,
        );

        expect(called!.host, 'kitsu.io');
        expect(called!.path, '/api/edge/anime');
        // Kitsu yêu cầu header UA + Accept JSON:API (thiếu là 403).
        expect(sent!.headers['user-agent'], isNotEmpty);
        expect(sent!.headers['accept'], 'application/vnd.api+json');
        // Phân trang theo offset, không phải number.
        expect(called!.queryParameters, containsPair('sort', '-user_count'));
        expect(called!.queryParameters, contains('page[limit]'));
        expect(called!.queryParameters, contains('page[offset]'));

        expect(movies, isNotEmpty);
        final first = movies.first;
        expect(first.id, isNotEmpty);
        expect(first.title, 'Attack on Titan');
        expect(first.poster, startsWith('https://'));
        backend.dispose();
      },
    );

    test('search: `filter[text]=` + parse kết quả', () async {
      final search = _fixture('search');
      Uri? called;
      final backend = _backend(body: search, onUrl: (u) => called = u);

      final movies = await backend.searchMovies('naruto', page: 1);

      expect(called!.path, '/api/edge/anime');
      expect(called!.queryParameters, containsPair('filter[text]', 'naruto'));
      expect(movies, isNotEmpty);
      // Naruto series -> subtype TV -> phim bộ (type 2).
      expect(movies.first.type, 2);
      backend.dispose();
    });

    test(
      'chi tiết theo id: envelope `{data:{}}` object đơn -> metadata đủ',
      () async {
        final detail = _fixture('detail');
        Uri? called;
        final backend = _backend(body: detail, onUrl: (u) => called = u);

        final movie = await backend.fetchMovieDetail('1376');

        expect(called!.path, '/api/edge/anime/1376');
        expect(movie.id, '1376');
        expect(movie.slug, isNotEmpty);
        expect(movie.title, 'Death Note'); // canonicalTitle
        expect(movie.description, contains('shinigami'));
        expect(movie.year, 2006); // startDate -> năm
        // averageRating 83.07 (thang 100) -> nhãn "★ 8.3"
        expect(movie.status, contains('8.3'));
        backend.dispose();
      },
    );

    test('fetchMovies áp lọc năm + loại khi filter bật', () async {
      final feed = _fixture('discovery');
      Uri? called;
      final backend = _backend(body: feed, onUrl: (u) => called = u);

      await backend.fetchMovies(filter: const MovieFilter(type: 2, year: 2007));

      expect(called!.queryParameters, containsPair('filter[year]', '2007'));
      expect(called!.queryParameters, containsPair('filter[subtype]', 'TV'));
      backend.dispose();
    });

    test(
      'fetchEpisodes trả metadata tập thật (số + tên) từ /episodes',
      () async {
        final eps = _fixture('episodes');
        Uri? called;
        final backend = KitsuBackend(
          client: MockClient((req) async {
            called = req.url;
            return _jsonResponse(eps);
          }),
        );

        final episodes = await backend.fetchEpisodes('1376');

        expect(called!.path, '/api/edge/anime/1376/episodes');
        expect(episodes, isNotEmpty);
        final first = episodes.first;
        expect(first.index, 1); // number
        expect(first.name, 'Rebirth'); // canonicalTitle tập
        // Không bao giờ có link phát trong metadata tập của Kitsu.
        expect(first.streamUrl, isNull);
        backend.dispose();
      },
    );

    test(
      'resolveStream trả về chính tập đó (metadata-only, không nổ)',
      () async {
        final backend = _backend(body: _fixture('empty'));
        final resolved = await backend.resolveStream(
          const Episode(movieId: '1376', season: 1, index: 1, name: 'x'),
        );
        expect(resolved.streamUrl, isNull);
        expect(resolved.index, 1);
        backend.dispose();
      },
    );

    test('categories/countries trả rỗng (không có endpoint)', () async {
      final backend = _backend(body: _fixture('empty'));
      expect(await backend.fetchCategories(), isEmpty);
      expect(await backend.fetchCountries(), isEmpty);
      backend.dispose();
    });

    test('search rỗng (`data:[]`) -> trả rỗng, không ném', () async {
      final backend = _backend(body: _fixture('empty'));
      final movies = await backend.searchMovies('zzzznothing');
      expect(movies, isEmpty);
      backend.dispose();
    });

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

    test(
      'status 429 -> ném ApiException (rate-limit, không nuốt thành rỗng)',
      () async {
        final backend = _backend(body: const {}, status: 429);
        expect(
          () => backend.fetchMovies(filter: const MovieFilter()),
          throwsA(isA<Object>()),
        );
        backend.dispose();
      },
    );
  });

  group('capabilities', () {
    test('kitsu: streams=false, hasSeries=true, year/type filter true', () {
      final c = kKitsuSource.capabilities;
      expect(c.streams, isFalse);
      expect(c.search, isTrue);
      // /anime/{id}/episodes trả tập thật -> phim bộ hiện danh sách tập.
      expect(c.hasSeries, isTrue);
      expect(c.categoryFilter, isFalse);
      expect(c.countryFilter, isFalse);
      // filter[year] và filter[subtype] chạy được (đã probe).
      expect(c.yearFilter, isTrue);
      expect(c.typeFilter, isTrue);
      expect(c.dubVi, isFalse);
      expect(c.subtitleVi, isFalse);
      expect(c.sorts, contains(SortOption.mostViewed));
      // streams mặc định vẫn true — mamphim/ophim không regress.
      expect(const SourceCapabilities().streams, isTrue);
    });
  });
}
