import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:me_phim/models/movie.dart';
import 'package:me_phim/models/watch.dart';
import 'package:me_phim/services/local_watching.dart';
import 'package:me_phim/services/movie_api.dart';
import 'package:me_phim/services/new_episodes.dart';

Future<LocalWatchingStore> _store() async {
  SharedPreferences.setMockInitialValues({});
  return LocalWatchingStore(await SharedPreferences.getInstance());
}

Movie _movie(String id, {required int episodes, int type = 2}) => Movie(
  id: id,
  slug: id,
  title: 'Phim $id',
  type: type,
  episodeCurrent: episodes,
);

EpisodeCount _count(int latest, {int index = 0}) =>
    (latest: latest, index: index);

/// Xem tập [episode] của phim [id] khi phim đang có [episodes] tập.
Future<void> _watch(
  LocalWatchingStore store,
  String source,
  String id, {
  int episode = 1,
  required int episodes,
  int type = 2,
}) => store.record(
  source,
  watch: Watch(
    movie: _movie(id, episodes: episodes, type: type),
    season: 1,
    episodeIndex: episode,
    updatedAt: DateTime.now(),
    source: source,
  ),
);

/// App biết người dùng xem tới tập nào nhưng **không bao giờ tự biết phim đã ra
/// thêm tập** — phải đi hỏi lại nguồn. Hai điều phải đúng: chỉ báo phần *vừa
/// ra* (không phải phần xem chưa tới), và không bao giờ báo bừa khi chưa có mốc
/// để trừ.
void main() {
  final a = SourceRegistry.fallback.id;
  // Registry chỉ đăng ký một nguồn, nhưng kho phải soát được cả mục mang id
  // nguồn lạ — file sao lưu từ bản có nhiều nguồn hơn vẫn nhập vào được.
  const b = 'nguon-khac';

  group('mốc "đã thấy tới đâu"', () {
    test('xem xong thì mốc bằng số tập lúc đó, chưa có gì mới', () async {
      final s = await _store();
      await _watch(s, a, 'x', episode: 3, episodes: 10);

      final w = s.all().single;
      expect(w.seenEpisodes, 10);
      expect(w.freshEpisodes, 0);
    });

    test('nguồn không cho số tập thì giữ mốc cũ', () async {
      // Nếu để mốc tụt về 0, lượt soát sau phải dựng lại mốc từ đầu và im lặng
      // mất một vòng — tập ra trong lúc đó không ai báo.
      final s = await _store();
      await _watch(s, a, 'x', episodes: 10);
      await _watch(s, a, 'x', episode: 2, episodes: 0);
      expect(s.all().single.seenEpisodes, 10);
    });

    test('chưa có mốc thì không bao giờ báo tập mới', () async {
      final s = await _store();
      await _watch(s, a, 'x', episodes: 0);
      expect(s.all().single.freshEpisodes, 0);
    });

    test('mốc đi theo file sao lưu sang máy khác', () async {
      final s1 = await _store();
      await _watch(s1, a, 'x', episodes: 10);
      await s1.noteLatest(a, 'x', 13);

      final s2 = await _store();
      expect(await s2.mergeRaw(s1.exportRaw()), 1);
      expect(s2.all().single.freshEpisodes, 3);
    });
  });

  group('ghi kết quả hỏi nguồn', () {
    test('lần đầu biết số tập thì lấy làm mốc, không báo', () async {
      // Không có mốc mà báo thì hoá ra báo cả những tập vốn nằm đó từ trước.
      final s = await _store();
      await _watch(s, a, 'x', episodes: 0);

      expect(await s.noteLatest(a, 'x', 24), isFalse);
      expect(s.all().single.seenEpisodes, 24);
      expect(s.all().single.freshEpisodes, 0);
    });

    test('nguồn ra thêm tập thì báo đúng số vừa ra', () async {
      final s = await _store();
      await _watch(s, a, 'x', episodes: 10);

      expect(await s.noteLatest(a, 'x', 13), isTrue);
      expect(s.all().single.freshEpisodes, 3);
    });

    test('hỏi lại mà số không đổi thì thôi', () async {
      final s = await _store();
      await _watch(s, a, 'x', episodes: 10);
      expect(await s.noteLatest(a, 'x', 10), isFalse);
      expect(s.all().single.freshEpisodes, 0);
    });

    test('hỏi hụt (nguồn lỗi) không đụng vào số liệu', () async {
      final s = await _store();
      await _watch(s, a, 'x', episodes: 10);
      await s.noteLatest(a, 'x', 13);

      expect(await s.noteLatest(a, 'x', 0), isFalse);
      expect(s.all().single.freshEpisodes, 3); // vẫn còn nguyên
      expect(s.all().single.checkedAt, isNotNull);
    });

    test('phim không có trong kho thì bỏ qua', () async {
      final s = await _store();
      expect(await s.noteLatest(a, 'lạ', 10), isFalse);
      expect(s.all(), isEmpty);
    });

    test('mở phim ra là tắt huy hiệu, không đợi xem xong', () async {
      final s = await _store();
      await _watch(s, a, 'x', episode: 3, episodes: 10);
      await s.noteLatest(a, 'x', 13);

      await s.markSeen(a, 'x');
      expect(s.all().single.freshEpisodes, 0);
      // Vẫn nhớ xem tới đâu — "đã thấy" không phải "đã xem".
      expect(s.all().single.episodeIndex, 3);
    });

    test('xem tiếp khi đã ra thêm tập cũng tắt huy hiệu', () async {
      final s = await _store();
      await _watch(s, a, 'x', episodes: 10);
      await s.noteLatest(a, 'x', 13);
      expect(s.all().single.freshEpisodes, 3);

      await _watch(s, a, 'x', episode: 11, episodes: 13);
      expect(s.all().single.freshEpisodes, 0);
    });
  });

  group('số đếm cho chấm đỏ', () {
    test('đếm số phim có tập mới, không phải số tập', () async {
      final s = await _store();
      await _watch(s, a, 'x', episodes: 10);
      await _watch(s, a, 'y', episodes: 10);
      expect(s.freshCount, 0);

      await s.noteLatest(a, 'x', 15); // +5 tập
      await s.noteLatest(a, 'y', 11); // +1 tập
      expect(s.freshCount, 2);

      await s.markSeen(a, 'x');
      expect(s.freshCount, 1);
    });

    test('kho báo cho người nghe mỗi lần đổi', () async {
      // Thanh điều hướng vẽ lại chấm đỏ nhờ tín hiệu này.
      final s = await _store();
      var beats = 0;
      s.addListener(() => beats++);
      await _watch(s, a, 'x', episodes: 10);
      await s.noteLatest(a, 'x', 12);
      expect(beats, 2);
    });
  });

  group('chọn mục để đi hỏi', () {
    test('bỏ mục vừa hỏi, giữ mục đã quá hạn', () async {
      final s = await _store();
      await _watch(s, a, 'x', episodes: 10);
      await _watch(s, a, 'y', episodes: 10);

      final t0 = DateTime(2026, 1, 1, 12);
      await s.noteLatest(a, 'x', 10, now: t0);

      const ttl = Duration(minutes: 30);
      final soon = t0.add(const Duration(minutes: 10));
      expect(s.dueForCheck(ttl: ttl, now: soon).map((w) => w.movie.id), ['y']);

      final later = t0.add(const Duration(minutes: 31));
      expect(
        s.dueForCheck(ttl: ttl, now: later).map((w) => w.movie.id),
        containsAll(['x', 'y']),
      );
    });

    test('phim lẻ không bao giờ đi hỏi lại', () async {
      // Phim lẻ không ra thêm tập — hỏi lại là phí một request mỗi nửa tiếng.
      final s = await _store();
      await _watch(s, a, 'lẻ', episodes: 1, type: 1);
      expect(s.dueForCheck(ttl: const Duration(minutes: 30)), isEmpty);
    });

    test('không hỏi quá số mục cho phép mỗi lượt', () async {
      final s = await _store();
      for (var i = 0; i < 5; i++) {
        await _watch(s, a, 'p$i', episodes: 10);
      }
      expect(
        s.dueForCheck(ttl: const Duration(minutes: 30), limit: 2).length,
        2,
      );
    });
  });

  group('lượt soát', () {
    test('hỏi từng nguồn rồi báo số phim vừa ra tập', () async {
      final s = await _store();
      await _watch(s, a, 'x', episodes: 10);
      await _watch(s, b, 'y', episodes: 20);

      final asked = <String>[];
      final checker = NewEpisodeChecker(
        store: s,
        probe: (w) async {
          asked.add('${w.source}/${w.movie.id}');
          return _count(w.movie.id == 'x' ? 12 : 20);
        },
      );

      expect(await checker.run(), 1);
      expect(asked, containsAll(['$a/x', '$b/y']));
      expect(s.all().firstWhere((w) => w.movie.id == 'x').freshEpisodes, 2);
    });

    test('một nguồn chết không làm hỏng cả lượt', () async {
      final s = await _store();
      await _watch(s, a, 'chết', episodes: 10);
      await _watch(s, a, 'sống', episodes: 10);

      final checker = NewEpisodeChecker(
        store: s,
        probe: (w) async {
          if (w.movie.id == 'chết') throw Exception('nguồn sập');
          return _count(13);
        },
      );

      expect(await checker.run(), 1);
      expect(s.all().firstWhere((w) => w.movie.id == 'sống').freshEpisodes, 3);
    });

    test('nguồn treo không giữ cả lượt soát lại', () async {
      final s = await _store();
      await _watch(s, a, 'treo', episodes: 10);

      final checker = NewEpisodeChecker(
        store: s,
        probe: (_) =>
            Future.delayed(const Duration(seconds: 30), () => _count(99)),
        timeout: const Duration(milliseconds: 20),
      );

      expect(await checker.run(), 0);
      expect(s.all().single.freshEpisodes, 0);
    });

    test('lượt sau trong hạn TTL không hỏi lại', () async {
      final s = await _store();
      await _watch(s, a, 'x', episodes: 10);

      var asked = 0;
      final checker = NewEpisodeChecker(
        store: s,
        probe: (_) async {
          asked++;
          return _count(10);
        },
      );

      await checker.run();
      await checker.run();
      expect(asked, 1);
    });

    test('không hỏi song song quá mức cho phép', () async {
      // Nhiều nguồn khác nhau, mở tab là bắn hết một lượt — phải có trần.
      final s = await _store();
      for (var i = 0; i < 6; i++) {
        await _watch(s, a, 'p$i', episodes: 10);
      }

      var live = 0;
      var peak = 0;
      final checker = NewEpisodeChecker(
        store: s,
        probe: (_) async {
          live++;
          peak = peak > live ? peak : live;
          await Future.delayed(const Duration(milliseconds: 5));
          live--;
          return _count(10);
        },
        concurrency: 2,
      );

      await checker.run();
      expect(peak, lessThanOrEqualTo(2));
    });

    test('kho rỗng thì không hỏi gì', () async {
      final s = await _store();
      var asked = 0;
      final checker = NewEpisodeChecker(
        store: s,
        probe: (_) async {
          asked++;
          return _count(1);
        },
      );
      expect(await checker.run(), 0);
      expect(asked, 0);
    });

    test(
      'phần cũ chèn lên trước -> dời số thứ tự, không báo nhầm tập mới',
      () async {
        // YouTube: đang xem phần thứ 9/12; lượt soát tìm thêm 2 phần cũ + 1
        // phần mới -> phần đang xem giờ là thứ 11/15.
        final s = await _store();
        await s.record(
          a,
          watch: Watch(
            movie: const Movie(
              id: 'yt',
              slug: 'yt',
              title: 'Bộ',
              type: 2,
              episodeTotal: 12,
              episodeCurrent: 12,
            ),
            season: 1,
            episodeIndex: 9,
            source: a,
          ),
        );
        final checker = NewEpisodeChecker(
          store: s,
          probe: (_) async => _count(15, index: 11),
        );

        expect(await checker.run(), 1);
        final w = s.all().single;
        expect(w.episodeIndex, 11);
        expect(w.freshEpisodes, 1, reason: '2 phần cũ không tính là mới');
        expect(w.remainingEpisodes, 4);
      },
    );
  });

  group('còn N tập', () {
    Watch at(int index, {int total = 0, int current = 0}) => Watch(
      movie: Movie(
        id: 'm',
        slug: 'm',
        title: 'M',
        type: 2,
        episodeTotal: total,
        episodeCurrent: current,
      ),
      season: 1,
      episodeIndex: index,
    );

    test('tổng dự kiến lớn hơn số đã ra -> theo tổng', () {
      expect(at(201, total: 500, current: 210).remainingEpisodes, 299);
    });

    test('nguồn ra thêm tập sau lần xem -> theo số đã ra', () {
      expect(at(9, total: 12, current: 15).remainingEpisodes, 6);
    });

    test('không biết tổng -> không hiện', () {
      expect(at(3, current: 10).remainingEpisodes, 0);
    });
  });
}
