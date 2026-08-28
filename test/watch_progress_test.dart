import 'package:flutter_test/flutter_test.dart';
import 'package:me_phim/services/search_history.dart';
import 'package:me_phim/services/source/source_registry.dart';
import 'package:me_phim/services/watch_progress.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<WatchProgressStore> _store() async {
  SharedPreferences.resetStatic();
  SharedPreferences.setMockInitialValues({});
  return WatchProgressStore(await SharedPreferences.getInstance());
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final source = SourceRegistry.fallback;

  group('WatchProgressStore', () {
    test('chưa xem thì không có vị trí', () async {
      final s = await _store();
      expect(s.spot(source, movieId: 'm1', season: 1, episodeIndex: 0), isNull);
    });

    test('lưu rồi đọc lại đúng vị trí của đúng tập', () async {
      final s = await _store();
      await s.save(
        source,
        movieId: 'm1',
        season: 1,
        episodeIndex: 3,
        positionMs: 90000,
        durationMs: 300000,
      );

      final spot = s.spot(source, movieId: 'm1', season: 1, episodeIndex: 3);
      expect(spot?.positionMs, 90000);
      expect(spot?.durationMs, 300000);

      // Tập bên cạnh phải sạch — nhầm khoá là mở tập 4 lại tua tới phút 1:30.
      expect(s.spot(source, movieId: 'm1', season: 1, episodeIndex: 4), isNull);
      expect(s.spot(source, movieId: 'm1', season: 2, episodeIndex: 3), isNull);
      expect(s.spot(source, movieId: 'm2', season: 1, episodeIndex: 3), isNull);
    });

    test('vị trí âm bị kẹp về 0', () async {
      final s = await _store();
      await s.save(
        source,
        movieId: 'm1',
        season: 1,
        episodeIndex: 0,
        positionMs: -5,
        durationMs: -1,
      );
      final spot = s.spot(source, movieId: 'm1', season: 1, episodeIndex: 0);
      expect(spot?.positionMs, 0);
      expect(spot?.durationMs, 0);
    });

    group('movieProgress', () {
      test('trả tỉ lệ mọi tập trong một lần đọc bảng', () async {
        final s = await _store();
        await s.save(
          source,
          movieId: 'm1',
          season: 1,
          episodeIndex: 0,
          positionMs: 50,
          durationMs: 100,
        );
        await s.save(
          source,
          movieId: 'm1',
          season: 1,
          episodeIndex: 1,
          positionMs: 100,
          durationMs: 100,
        );

        expect(s.movieProgress(source, 'm1'), {'1:0': 0.5, '1:1': 1.0});
      });

      test('vị trí vượt độ dài vẫn kẹp về 1.0', () async {
        final s = await _store();
        await s.save(
          source,
          movieId: 'm1',
          season: 1,
          episodeIndex: 0,
          positionMs: 500,
          durationMs: 100,
        );
        expect(s.movieProgress(source, 'm1')['1:0'], 1.0);
      });

      test('chưa biết độ dài nhưng đã xem -> vẫn đánh dấu "đang xem"', () async {
        final s = await _store();
        await s.save(
          source,
          movieId: 'm1',
          season: 1,
          episodeIndex: 0,
          positionMs: 1200,
          durationMs: 0,
        );
        // Không được là 0: dòng đó phải hiện dấu đã đụng tới, dù chưa tính nổi %.
        expect(s.movieProgress(source, 'm1')['1:0'], greaterThan(0));
      });

      test('phim chưa xem trả map rỗng', () async {
        final s = await _store();
        expect(s.movieProgress(source, 'chưa-xem'), isEmpty);
      });
    });

    group('sao lưu', () {
      test('exportTable rỗng khi chưa có gì', () async {
        final s = await _store();
        expect(s.exportTable(source), isEmpty);
      });

      test('mergeTable chỉ tiến, không lùi', () async {
        final s = await _store();
        await s.save(
          source,
          movieId: 'm1',
          season: 1,
          episodeIndex: 0,
          positionMs: 9000,
          durationMs: 10000,
        );
        final now = DateTime.now().millisecondsSinceEpoch;

        // File sao lưu cũ hơn: nhập vào không được kéo tiến độ lùi lại.
        final updated = await s.mergeTable(source, {
          'm1': {
            '1:0': {'p': 10, 'd': 10000, 't': now - 60000},
          },
        });
        expect(updated, 0);
        expect(
          s.spot(source, movieId: 'm1', season: 1, episodeIndex: 0)?.positionMs,
          9000,
        );

        // File mới hơn thì thắng.
        final updated2 = await s.mergeTable(source, {
          'm1': {
            '1:0': {'p': 9500, 'd': 10000, 't': now + 60000},
          },
        });
        expect(updated2, 1);
        expect(
          s.spot(source, movieId: 'm1', season: 1, episodeIndex: 0)?.positionMs,
          9500,
        );
      });

      test('mergeTable mang tập mới của phim đã có về máy', () async {
        final s = await _store();
        await s.save(
          source,
          movieId: 'm1',
          season: 1,
          episodeIndex: 0,
          positionMs: 100,
          durationMs: 1000,
        );

        await s.mergeTable(source, {
          'm1': {
            '1:1': {
              'p': 500,
              'd': 1000,
              't': DateTime.now().millisecondsSinceEpoch,
            },
          },
        });

        // Tập cũ còn nguyên, tập mới được thêm vào.
        expect(s.movieProgress(source, 'm1').keys, containsAll(['1:0', '1:1']));
      });
    });
  });

  group('SearchHistoryStore', () {
    Future<SearchHistoryStore> store() async {
      SharedPreferences.resetStatic();
      SharedPreferences.setMockInitialValues({});
      return SearchHistoryStore(await SharedPreferences.getInstance());
    }

    test('mới nhất lên đầu, tìm lại không nhân đôi', () async {
      final s = await store();
      await s.add('a');
      await s.add('b');
      await s.add('a');
      expect(s.all(), ['a', 'b']);
    });

    test('từ khoá trắng bị bỏ qua', () async {
      final s = await store();
      await s.add('   ');
      await s.add('');
      expect(s.all(), isEmpty);
    });

    test('cắt còn 8 mục gần nhất', () async {
      final s = await store();
      for (var i = 0; i < 12; i++) {
        await s.add('t$i');
      }
      expect(s.all(), hasLength(8));
      expect(s.all().first, 't11');
      expect(s.all(), isNot(contains('t0')));
    });

    test('xoá đúng một từ khoá, giữ phần còn lại', () async {
      final s = await store();
      await s.add('a');
      await s.add('b');
      await s.add('c');
      await s.remove('b');
      expect(s.all(), ['c', 'a']);
    });

    test('xoá từ khoá không có là không làm gì', () async {
      final s = await store();
      await s.add('a');
      await s.remove('không-có');
      expect(s.all(), ['a']);
    });
  });
}
