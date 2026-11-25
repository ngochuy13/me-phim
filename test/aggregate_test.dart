import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:me_phim/models/category.dart';
import 'package:me_phim/models/episode.dart';
import 'package:me_phim/models/movie.dart';
import 'package:me_phim/services/aggregate/aggregated_movies.dart';
import 'package:me_phim/services/aggregate/movie_merge.dart';
import 'package:me_phim/services/aggregate/source_api_pool.dart';
import 'package:me_phim/services/feed_cache.dart';
import 'package:me_phim/services/movie_api.dart';
import 'package:me_phim/services/movie_backend.dart';

/// Backend giả trả một danh sách cố định.
class _Fake extends MovieBackend {
  _Fake(this.movies, {this.fail = false, this.pages = 1, this.asked});

  final List<Movie> movies;
  final bool fail;

  /// Số trang có phim — trang sau đó trả rỗng.
  final int pages;

  /// Ghi lại từng trang bị hỏi, để bắt lượt gom cày trang vô ích.
  final List<int>? asked;

  @override
  Future<List<Movie>> fetchMovies({
    required MovieFilter filter,
    int page = 1,
  }) async {
    asked?.add(page);
    if (fail) throw const ApiException('site chết');
    return page > pages ? const [] : movies;
  }

  @override
  Future<List<Movie>> searchMovies(String keyword, {int page = 1}) async =>
      page > pages ? const [] : movies;
  @override
  Future<Movie> fetchMovieDetail(String id) async =>
      Movie(id: id, slug: id, title: id);
  @override
  Future<List<Episode>> fetchEpisodes(String movieId) async => const [];
  @override
  Future<Episode> resolveStream(Episode episode) async => episode;
  @override
  Future<List<Category>> fetchCategories() async => const [];
  @override
  Future<List<Category>> fetchCountries() async => const [];
  @override
  void dispose() {}
}

MovieSource fakeSource(
  String id, {
  required bool streams,
  List<Movie> movies = const [],
  bool fail = false,
  int pages = 1,
  List<int>? asked,
}) => MovieSource(
  id: id,
  label: id,
  host: '$id.test',
  description: '',
  capabilities: SourceCapabilities(streams: streams),
  build: () => _Fake(movies, fail: fail, pages: pages, asked: asked),
);

Movie movie(
  String title, {
  int year = 2024,
  String origin = '',
  DateTime? updatedAt,
}) => Movie(
  id: '$title-$year',
  slug: title,
  title: title,
  originTitle: origin,
  year: year,
  updatedAt: updatedAt,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('MovieFingerprint', () {
    test('khớp qua tên gốc khi tên hiển thị khác nhau', () {
      final vi = MovieFingerprint.of(
        movie('Thanh Gươm Diệt Quỷ', origin: 'Kimetsu no Yaiba'),
      );
      final jp = MovieFingerprint.of(movie('Kimetsu no Yaiba'));

      expect(
        vi.matches(jp),
        isTrue,
        reason: 'nguồn Việt và nguồn metadata gọi phim bằng hai cái tên',
      );
    });

    test('lệch một năm vẫn là một phim', () {
      expect(
        MovieFingerprint.of(
          movie('Dune', year: 2021),
        ).matches(MovieFingerprint.of(movie('Dune', year: 2022))),
        isTrue,
        reason: 'chiếu Nhật vs chiếu quốc tế lệch nhau là chuyện thường',
      );
    });

    test('lệch nhiều năm là hai phim khác nhau (bản làm lại)', () {
      expect(
        MovieFingerprint.of(
          movie('Dune', year: 1984),
        ).matches(MovieFingerprint.of(movie('Dune', year: 2021))),
        isFalse,
      );
    });

    test('nguồn không trả năm thì khớp với mọi năm', () {
      expect(
        MovieFingerprint.of(
          movie('Dune', year: 0),
        ).matches(MovieFingerprint.of(movie('Dune', year: 2021))),
        isTrue,
      );
    });
  });

  group('MovieMerger', () {
    Movie from(String source, String title, {int year = 2024}) =>
        movie(title, year: year).withOrigin(source);

    bool onlyPlay(String id) => id == 'play';

    test('tên toàn chữ Hán không bị coi là thẻ hỏng, trùng thì vẫn gộp', () {
      // Lọc tên theo a–z từng biến cả ba tên này thành rỗng -> bị bỏ sạch.
      final out = MovieMerger(canStream: onlyPlay).take([
        from('play', '百草追凶'),
        from('play', '永夜之王'),
        from('play', '永夜之王'),
      ]);

      expect(out.map((m) => m.title), ['百草追凶', '永夜之王']);
    });

    test('bản đại diện phải là nguồn XEM ĐƯỢC, không phải bản đầu', () {
      final merged = MovieMerger(
        canStream: onlyPlay,
      ).take([from('meta', 'Dune'), from('play', 'Dune')]).single;

      expect(
        merged.sourceId,
        'play',
        reason: 'bấm vào thẻ là để xem, metadata chỉ để trang trí',
      );
      expect(merged.mirrors.single.sourceId, 'meta');
    });

    test('nguồn ưu tiên chỉ thắng khi nó xem được', () {
      final merged = MovieMerger(
        canStream: onlyPlay,
        preferredSourceId: 'meta',
      ).take([from('meta', 'Dune'), from('play', 'Dune')]).single;

      expect(merged.sourceId, 'play');
    });

    test('metadata của nguồn kia được vá vào thẻ xem được', () {
      final rich = Movie(
        id: 'm',
        slug: 'dune',
        title: 'Dune',
        year: 2024,
        description: 'Mô tả đầy đủ',
        backdrop: 'https://x/backdrop.jpg',
        episodeTotal: 12,
      ).withOrigin('meta');
      final thin = Movie(
        id: 'p',
        slug: 'dune',
        title: 'Dune',
        year: 2024,
      ).withOrigin('play');

      final merged = MovieMerger(canStream: onlyPlay).take([rich, thin]).single;

      expect(merged.sourceId, 'play', reason: 'vẫn xem được');
      expect(merged.description, 'Mô tả đầy đủ');
      expect(merged.backdrop, 'https://x/backdrop.jpg');
      expect(merged.episodeTotal, 12);
    });

    test('requireStream: phim không nguồn nào phát được thì bị loại', () {
      final merged = MovieMerger(
        canStream: onlyPlay,
        requireStream: true,
      ).take([from('meta', 'Chỉ Có Metadata'), from('play', 'Xem Được')]);

      expect(merged.map((m) => m.title), ['Xem Được']);
    });

    test('không requireStream (tìm kiếm) thì vẫn hiện phim chưa xem được', () {
      final merged = MovieMerger(
        canStream: onlyPlay,
      ).take([from('meta', 'Chỉ Có Metadata')]);

      expect(
        merged,
        hasLength(1),
        reason: 'gõ đúng tên mà app bảo "không có" còn tệ hơn',
      );
    });

    test('phim bị loại vì chưa xem được KHÔNG bị nhớ là đã phát', () {
      final merger = MovieMerger(canStream: onlyPlay, requireStream: true);
      merger.take([from('meta', 'Dune')]); // bị loại

      // Lượt sau nguồn phát mới trả về -> phải hiện, không bị coi là trùng.
      expect(merger.take([from('play', 'Dune')]), hasLength(1));
    });
  });

  group('AggregatedMovies', () {
    late MovieApi primary;
    late SourceApiPool pool;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      primary = MovieApi(source: fakeSource('primary', streams: true));
      pool = SourceApiPool(primary: primary);
      addTearDown(() {
        pool.dispose();
        primary.dispose();
      });
    });

    test('trang chủ chỉ hiện phim có nguồn xem được', () async {
      final sources = [
        fakeSource('meta', streams: false, movies: [movie('Chỉ Metadata')]),
        fakeSource('play', streams: true, movies: [movie('Xem Được')]),
      ];

      final list = await AggregatedMovies(
        pool: pool,
        sources: sources,
        preferred: null,
      ).listing(const MovieFilter()).nextBatch();

      expect(list.map((m) => m.title), ['Xem Được']);
    });

    test('tìm kiếm vẫn trả cả phim chưa xem được', () async {
      final sources = [
        fakeSource('meta', streams: false, movies: [movie('Chỉ Metadata')]),
      ];

      final list = await AggregatedMovies(
        pool: pool,
        sources: sources,
        preferred: null,
      ).search('metadata').nextBatch();

      expect(list.map((m) => m.title), ['Chỉ Metadata']);
    });

    test('một nguồn chết không làm hỏng lượt gom', () async {
      final sources = [
        fakeSource('play', streams: true, movies: [movie('Xem Được')]),
        fakeSource('dead', streams: true, fail: true),
      ];
      final feed = AggregatedMovies(
        pool: pool,
        sources: sources,
        preferred: null,
      ).listing(const MovieFilter());

      final list = await feed.nextBatch();

      expect(list.map((m) => m.title), ['Xem Được']);
      expect(feed.scope.failed, 1);
      expect(feed.scope.live, 1);
    });

    test('hết nguồn phát là hết phim, không cày trang metadata', () async {
      final metaPages = <int>[];
      final feed = AggregatedMovies(
        pool: pool,
        sources: [
          fakeSource('play', streams: true, movies: [movie('Xem Được')]),
          // Jikan/Kitsu có cả nghìn trang, nhưng không phim nào của riêng
          // chúng được lên trang chủ.
          fakeSource(
            'meta',
            streams: false,
            movies: [movie('Chỉ Metadata')],
            pages: 1000,
            asked: metaPages,
          ),
        ],
        preferred: null,
      ).listing(const MovieFilter());

      expect((await feed.nextBatch()).map((m) => m.title), ['Xem Được']);
      expect(await feed.nextBatch(), isEmpty, reason: 'nguồn phát đã cạn');
      expect(
        metaPages.length,
        lessThan(5),
        reason: 'cày nghìn trang metadata rồi vứt sạch = spinner quay cả phút',
      );
    });

    test('mọi phim đều gắn nguồn nó đến từ', () async {
      final sources = [
        fakeSource('play', streams: true, movies: [movie('A'), movie('B')]),
      ];

      final list = await AggregatedMovies(
        pool: pool,
        sources: sources,
        preferred: null,
      ).listing(const MovieFilter()).nextBatch();

      expect(list.every((m) => m.sourceId == 'play'), isTrue);
    });
  });

  group('sắp theo ngày cập nhật', () {
    DateTime day(int d) => DateTime(2026, 9, d);

    test('mới nhất lên đầu; phim không có ngày giữ nguyên chỗ', () async {
      final primary = MovieApi(source: fakeSource('primary', streams: true));
      final pool = SourceApiPool(primary: primary);
      addTearDown(() {
        pool.dispose();
        primary.dispose();
      });
      final sources = [
        fakeSource(
          'a',
          streams: true,
          movies: [
            movie('a-cũ', updatedAt: day(1)),
            movie('a-mới', updatedAt: day(9)),
          ],
        ),
        // Nguồn metadata hay thiếu ngày — không được vì thế mà biến mất.
        fakeSource('b', streams: true, movies: [movie('b-1'), movie('b-2')]),
      ];

      final list = await AggregatedMovies(
        pool: pool,
        sources: sources,
        preferred: null,
      ).listing(const MovieFilter()).nextBatch();

      expect(list.map((m) => m.title), ['a-mới', 'b-1', 'a-cũ', 'b-2']);
    });
  });

  group('FeedCache.scopeKey', () {
    test('cùng tập nguồn -> cùng khoá, bất kể thứ tự', () {
      expect(
        FeedCache.scopeKey(['a', 'b', 'c']),
        FeedCache.scopeKey(['c', 'a', 'b']),
      );
    });

    test('bật/tắt một nguồn là đổi khoá', () {
      expect(
        FeedCache.scopeKey(['a', 'b']),
        isNot(FeedCache.scopeKey(['a', 'b', 'c'])),
      );
    });
  });
}
