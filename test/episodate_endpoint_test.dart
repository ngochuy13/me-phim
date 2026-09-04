import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:me_phim/models/episode.dart';
import 'package:me_phim/services/api_types.dart';
import 'package:me_phim/services/source/source_capabilities.dart';
import 'package:me_phim/services/sources/episodate/episodate_backend.dart';

/// Đọc fixture JSON thật đã probe từ episodate.com (bước 1).
Map<String, dynamic> _fixture(String name) =>
    json.decode(File('test/fixtures/episodate/$name.json').readAsStringSync())
        as Map<String, dynamic>;

/// Dựng backend với MockClient trả về theo cấu hình JSON (không phụ thuộc URL);
/// spy riêng để khẳng định URL/query đúng.
EpisodateBackend _backend({
  required Map<String, dynamic> body,
  void Function(Uri)? onUrl,
}) => EpisodateBackend(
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
  group('EpisodateBackend endpoint', () {
    test(
      'fetchMovies (most-popular): gọi đúng URL + parse ra Movie bằng permalink',
      () async {
        final feed = _fixture('most_popular');
        Uri? called;
        final backend = _backend(body: feed, onUrl: (u) => called = u);

        final movies = await backend.fetchMovies(
          filter: const MovieFilter(),
          page: 1,
        );

        expect(called!.host, 'www.episodate.com');
        expect(called!.path, '/api/most-popular');
        expect(called!.queryParameters['page'], '1');

        expect(movies, isNotEmpty);
        // id = slug permalink — vì chi tiết nhận slug qua `?q=`, không nhận id số.
        final first = movies.first;
        expect(first.id, 'the-flash');
        expect(first.slug, 'the-flash');
        expect(first.title, 'The Flash');
        expect(first.year, 2014); // rút từ start_date "2014-10-07"
        // Ảnh danh sách là `image_thumbnail_path` của episodate.
        expect(first.poster, startsWith('https://static.episodate.com'));
        // Episodate chỉ có phim bộ/TV -> type 2.
        expect(first.type, 2);
        backend.dispose();
      },
    );

    test('search: gọi đúng URL (?q=) + parse kết quả', () async {
      final search = _fixture('search');
      Uri? called;
      final backend = _backend(body: search, onUrl: (u) => called = u);

      final movies = await backend.searchMovies('breaking bad', page: 1);

      expect(called!.path, '/api/search');
      expect(called!.queryParameters['q'], 'breaking bad');
      expect(called!.queryParameters['page'], '1');
      expect(movies, isNotEmpty);
      expect(movies.first.id, 'breaking-bad');
      expect(movies.first.title, 'Breaking Bad');
      backend.dispose();
    });

    test(
      'chi tiết: parse tvShow (mô tả sạch HTML, thể loại, quốc gia, điểm, tổng tập)',
      () async {
        final backend = _backend(body: _fixture('detail'));
        final movie = await backend.fetchMovieDetail('breaking-bad');

        expect(movie.id, 'breaking-bad');
        expect(movie.title, 'Breaking Bad');
        expect(movie.year, 2008);
        // `description` HTML `<b>…</b>` được làm sạch -> không còn thẻ.
        expect(movie.description, isNotEmpty);
        expect(movie.description.contains('<'), isFalse);
        expect(movie.genres, contains('Crime'));
        expect(movie.countries, contains('US'));
        // rating "9.4194" -> nhãn "★ 9.4".
        expect(movie.status, contains('9.4'));
        // Episodate expose episodes[] metadata -> đếm được tổng tập.
        expect(movie.episodeTotal, 4); // fixture cắt còn 4 tập
        expect(movie.poster, startsWith('https://static.episodate.com'));
        backend.dispose();
      },
    );

    test(
      'episodes/streams: trả rỗng (metadata-only, không bao giờ nổ)',
      () async {
        final backend = _backend(body: _fixture('detail'));
        final eps = await backend.fetchEpisodes('breaking-bad');
        expect(eps, isEmpty);
        final resolved = await backend.resolveStream(
          const Episode(
            movieId: 'breaking-bad',
            season: 1,
            index: 1,
            name: 'x',
          ),
        );
        // resolveStream trả về chính tập đó — không có streamUrl.
        expect(resolved.streamUrl, isNull);
        backend.dispose();
      },
    );

    test('categories/countries trả rỗng (không có endpoint)', () async {
      final backend = _backend(body: _fixture('most_popular'));
      expect(await backend.fetchCategories(), isEmpty);
      expect(await backend.fetchCountries(), isEmpty);
      backend.dispose();
    });

    test(
      'search rỗng / most-popular rỗng -> trả rỗng và không ném lỗi',
      () async {
        final backend = _backend(body: _fixture('empty'));
        final movies = await backend.searchMovies('zz');
        expect(movies, isEmpty);
        backend.dispose();
      },
    );

    test(
      'chi tiết slug sai (`tvShow:[]`) -> Movie.unknown, không ném lỗi',
      () async {
        final backend = _backend(body: _fixture('empty'));
        final movie = await backend.fetchMovieDetail('no-such-show');
        expect(movie.title, isEmpty);
        backend.dispose();
      },
    );
  });

  group('capabilities', () {
    test('episodate: streams=false, hasSeries=true, các filter=false', () {
      final c = kEpisodateSource.capabilities;
      expect(c.streams, isFalse);
      expect(c.search, isTrue);
      // Episodate expose episodes[] metadata -> có phim bộ thật, nhưng không phát.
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
