import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:me_phim/models/episode.dart';
import 'package:me_phim/services/api_types.dart';
import 'package:me_phim/services/source/source_capabilities.dart';
import 'package:me_phim/services/sources/anilist/anilist_backend.dart';

/// Đọc fixture GraphQL thật đã probe từ anilist.co (bước 1).
Map<String, dynamic> _fixture(String name) =>
    json.decode(File('test/fixtures/anilist/$name.json').readAsStringSync());

/// MockClient trả body JSON; spy trên request để khẳng định method/body/URL.
AnilistBackend _backend(
  Map<String, dynamic> body, {
  void Function(http.BaseRequest)? onReq,
}) => AnilistBackend(
  client: MockClient((req) async {
    onReq?.call(req);
    return http.Response(
      json.encode(body),
      200,
      headers: {'content-type': 'application/json'},
    );
  }),
);

Map<String, dynamic> _bodyOf(http.BaseRequest req) =>
    json.decode((req as http.Request).body) as Map<String, dynamic>;

void main() {
  group('AnilistBackend endpoint', () {
    test(
      'fetchMovies (discovery): POST GraphQL đúng payload + parse Media bởi id',
      () async {
        final feed = _fixture('discovery');
        http.BaseRequest? sent;
        final backend = _backend(feed, onReq: (r) => sent = r);

        final movies = await backend.fetchMovies(
          filter: const MovieFilter(sort: SortOption.mostViewed),
          page: 1,
        );

        // POST (không GET) tới đúng host AniList.
        expect(sent!.method, 'POST');
        expect(sent!.url.host, 'graphql.anilist.co');
        // Header GraphQL bắt buộc để nhận JSON.
        expect(sent!.headers['accept'], 'application/json');
        expect(sent!.headers['content-type'], 'application/json');
        final payload = _bodyOf(sent!);
        // Discovery dùng biến `$sort` (không hardcode trong query) — sort vào
        // variables; mostViewed -> POPULARITY_DESC.
        expect(payload['variables']['sort'], ['POPULARITY_DESC']);
        expect(payload['query'], contains(r'sort: $sort'));
        expect(payload['variables']['page'], 1);
        expect(payload['variables']['year'], isNull); // chưa lọc năm
        // type=0 (tất cả) -> bỏ hẳn biến `formats` (format_in:[] làm media về []).
        expect(payload['variables'], isNot(contains('formats')));

        expect(movies, isNotEmpty);
        final first = movies.first;
        // AniList id số -> Movie.id dạng chuỗi số.
        expect(first.id, '16498');
        expect(first.title, 'Shingeki no Kyojin'); // romaji
        expect(first.originTitle, 'Attack on Titan'); // english
        expect(first.poster, startsWith('https://'));
        // format TV -> phim bộ (type 2); episodes là metadata số tập.
        expect(first.type, 2);
        expect(first.episodeTotal, 25);
        backend.dispose();
      },
    );

    test('fetchMovies áp lọc năm + loại khi filter bật', () async {
      http.BaseRequest? sent;
      final backend = _backend(_fixture('discovery'), onReq: (r) => sent = r);

      await backend.fetchMovies(filter: const MovieFilter(type: 1, year: 2019));
      final v = _bodyOf(sent!)['variables'] as Map<String, dynamic>;
      // seasonYear và format_in:MOVIE (phim lẻ) đầy đủ trong payload.
      expect(v['year'], 2019);
      expect(v['formats'], ['MOVIE']);
      backend.dispose();
    });

    test('search: `media(search:\$s)` + parse kết quả', () async {
      http.BaseRequest? sent;
      final backend = _backend(_fixture('search'), onReq: (r) => sent = r);

      final movies = await backend.searchMovies('naruto', page: 1);

      final payload = _bodyOf(sent!);
      expect(payload['variables']['s'], 'naruto');
      expect(movies, isNotEmpty);
      // NARUTO format TV -> phim bộ (type 2).
      expect(movies.first.type, 2);
      backend.dispose();
    });

    test(
      'chi tiết theo id: `Media(id:\$id)` object đơn -> metadata đủ',
      () async {
        http.BaseRequest? sent;
        final backend = _backend(_fixture('detail'), onReq: (r) => sent = r);

        final movie = await backend.fetchMovieDetail('20');

        final payload = _bodyOf(sent!);
        expect(
          payload['variables']['id'],
          20,
        ); // id số -> Int (không phải chuỗi)
        expect(movie.id, '20');
        expect(movie.title, 'NARUTO');
        expect(movie.originTitle, 'Naruto');
        // description sạch thẻ HTML (AniList sót `<i>`/`<br>` dù asHtml:false).
        expect(movie.description, isNot(contains('<br>')));
        expect(movie.description, contains('Kyuu'));
        expect(movie.year, 2002); // startDate.year
        // averageScore 80 (thang 100 của AniList) -> nhãn "★ 8.0"
        expect(movie.status, '★ 8.0');
        backend.dispose();
      },
    );

    test('search rỗng (`media:[]`) -> trả rỗng, không ném', () async {
      final backend = _backend(_fixture('empty'));
      expect(await backend.searchMovies('zzzznothing'), isEmpty);
      backend.dispose();
    });

    test('search từ khoá rỗng -> trả rỗng ngay, không gọi mạng', () async {
      var called = false;
      final backend = _backend(_fixture('empty'), onReq: (_) => called = true);
      expect(await backend.searchMovies('   '), isEmpty);
      expect(called, isFalse);
      backend.dispose();
    });

    test(
      'fetchEpisodes/categories/countries trả rỗng (không có endpoint)',
      () async {
        final backend = _backend(_fixture('empty'));
        expect(await backend.fetchEpisodes('20'), isEmpty);
        expect(await backend.fetchCategories(), isEmpty);
        expect(await backend.fetchCountries(), isEmpty);
        backend.dispose();
      },
    );

    test(
      'resolveStream trả về chính tập đó (metadata-only, không nổ)',
      () async {
        final backend = _backend(_fixture('empty'));
        final resolved = await backend.resolveStream(
          const Episode(movieId: '20', season: 1, index: 1, name: 'x'),
        );
        expect(resolved.streamUrl, isNull);
        backend.dispose();
      },
    );

    test(
      'body `errors[]` (dù HTTP 200) -> ném ApiException, không nuốt rỗng',
      () async {
        final backend = _backend(_fixture('error'));
        expect(
          () => backend.fetchMovies(filter: const MovieFilter()),
          throwsA(isA<ApiException>()),
        );
        backend.dispose();
      },
    );

    test('chi tiết `data.Media` null -> `Movie.unknown`, không ném', () async {
      final backend = _backend(_fixture('null'));
      final movie = await backend.fetchMovieDetail('999999');
      expect(movie.id, isEmpty);
      backend.dispose();
    });
  });

  group('capabilities', () {
    test('anilist: streams=false, hasSeries=false, year/type filter true', () {
      final c = kAnilistSource.capabilities;
      expect(c.streams, isFalse);
      expect(c.search, isTrue);
      // episodes chỉ là SỐ tập metadata, không có danh sách tập thật -> false.
      expect(c.hasSeries, isFalse);
      expect(c.categoryFilter, isFalse);
      expect(c.countryFilter, isFalse);
      // seasonYear và format_in chạy được (đã probe).
      expect(c.yearFilter, isTrue);
      expect(c.typeFilter, isTrue);
      expect(c.dubVi, isFalse);
      expect(c.subtitleVi, isFalse);
      expect(c.sorts, contains(SortOption.mostViewed));
      expect(c.sorts.length, 3);
      // streams mặc định vẫn true — mamphim/ophim không regress.
      expect(const SourceCapabilities().streams, isTrue);
    });
  });
}
