import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:me_phim/models/episode.dart';
import 'package:me_phim/services/api_types.dart';
import 'package:me_phim/services/source/source_capabilities.dart';
import 'package:me_phim/services/sources/jikan/jikan_backend.dart';

/// Đọc fixture JSON thật đã probe từ api.jikan.moe (bước 1).
Map<String, dynamic> _fixture(String name) =>
    json.decode(File('test/fixtures/jikan/$name.json').readAsStringSync());

/// Dựng response JSON cho MockClient qua `Response.bytes(utf8…)` — synopsis anime
/// chứa ký tự ngoài bảng Latin-1 (em-dash/ngoặc kép cong) nên không dùng
/// `http.Response(String…)` (mã hoá sai -> nổ "Invalid argument").
http.Response _jsonResponse(Object body, {int status = 200}) =>
    http.Response.bytes(
      utf8.encode(json.encode(body)),
      status,
      headers: {'content-type': 'application/json'},
    );

/// Một backend với MockClient trả theo mục; spy URI để khẳng định URL/query.
JikanBackend _backend({
  Map<String, dynamic>? body,
  void Function(Uri)? onUrl,
  int status = 200,
}) => JikanBackend(
  client: MockClient((req) async {
    onUrl?.call(req.url);
    return _jsonResponse(body ?? const {}, status: status);
  }),
);

void main() {
  group('JikanBackend endpoint', () {
    test(
      'fetchMovies (discovery): đúng URL top + parse movie bởi mal_id',
      () async {
        final feed = _fixture('discovery');
        Uri? called;
        http.BaseRequest? sent;
        final backend = JikanBackend(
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

        expect(called!.host, 'api.jikan.moe');
        expect(called!.path, '/v4/top/anime');
        expect(sent!.headers['user-agent'], isNotEmpty);

        expect(movies, isNotEmpty);
        final first = movies.first;
        // mal_id dùng làm Movie.id (khoá bền của nguồn).
        expect(first.id, isNotEmpty);
        expect(first.title, isNotEmpty);
        expect(first.poster, startsWith('https://'));
        // Frieren type TV -> phim bộ (2).
        expect(first.type, 2);
        backend.dispose();
      },
    );

    test('search: `?q=` + parse kết quả', () async {
      final search = _fixture('search');
      Uri? called;
      final backend = _backend(body: search, onUrl: (u) => called = u);

      final movies = await backend.searchMovies('frieren', page: 1);

      expect(called!.path, '/v4/anime');
      expect(called!.queryParameters, containsPair('q', 'frieren'));
      expect(movies, isNotEmpty);
      expect(movies.first.title, isNotEmpty);
      backend.dispose();
    });

    test(
      'chi tiết theo id: body `{data:{}}` object đơn -> metadata đủ',
      () async {
        final detail = _fixture('detail');
        Uri? called;
        final backend = _backend(body: detail, onUrl: (u) => called = u);

        final movie = await backend.fetchMovieDetail('1');

        expect(called!.path, '/v4/anime/1');
        expect(movie.id, '1');
        expect(movie.title, 'Cowboy Bebop');
        // title_english == title ("Cowboy Bebop") nên originTitle rỗng — chỉ giữ
        // originTitle khi tên Anh KHÁC tên hiển thị (như anilist).
        expect(movie.originTitle, isEmpty);
        expect(movie.description, isNotEmpty);
        expect(movie.year, 1998); // year / aired.from -> năm
        // type TV -> phim bộ (2).
        expect(movie.type, 2);
        // score 8.75 (thang 10) -> nhãn "★ 8.8"
        expect(movie.status, contains('8.8'));
        // genres[] lấp tag thể loại.
        expect(movie.genres, contains('Action'));
        backend.dispose();
      },
    );

    test(
      'fetchEpisodes trả rỗng (hasSeries:false — probe /episodes đều 504)',
      () async {
        final backend = _backend(body: _fixture('empty'));
        expect(await backend.fetchEpisodes('1'), isEmpty);
        backend.dispose();
      },
    );

    test(
      'resolveStream trả về chính tập đó (metadata-only, không nổ)',
      () async {
        final backend = _backend(body: _fixture('empty'));
        final resolved = await backend.resolveStream(
          const Episode(movieId: '1', season: 1, index: 1, name: 'x'),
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
      'status 504/429 -> ném ApiException (upstream lỗi, không nuốt thành rỗng)',
      () async {
        final backend504 = _backend(status: 504);
        expect(
          () => backend504.fetchMovies(filter: const MovieFilter()),
          throwsA(isA<Object>()),
        );
        backend504.dispose();
        final backend429 = _backend(status: 429);
        expect(() => backend429.searchMovies('naruto'), throwsA(isA<Object>()));
        backend429.dispose();
      },
    );
  });

  group('capabilities', () {
    test('jikan: streams=false, hasSeries=false, mọi filter false, 1 sort', () {
      final c = kJikanSource.capabilities;
      expect(c.streams, isFalse);
      expect(c.search, isTrue);
      // Probe /anime/{id}/episodes đều 504 (MAL nghẽn) — không xác nhận được
      // danh sách tập thật nên trung thực khai false (như anilist).
      expect(c.hasSeries, isFalse);
      expect(c.categoryFilter, isFalse);
      expect(c.countryFilter, isFalse);
      expect(c.yearFilter, isFalse);
      expect(c.typeFilter, isFalse);
      // Feed top cố định -> không đổi sort, để 1 mục -> UI ẩn menu.
      expect(c.sorts, [SortOption.mostViewed]);
      expect(c.dubVi, isFalse);
      expect(c.subtitleVi, isFalse);
      // streams mặc định vẫn true — mamphim/ophim không regress.
      expect(const SourceCapabilities().streams, isTrue);
    });
  });
}
