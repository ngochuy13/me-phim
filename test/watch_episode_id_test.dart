import 'package:flutter_test/flutter_test.dart';
import 'package:me_phim/models/episode.dart';
import 'package:me_phim/models/movie.dart';
import 'package:me_phim/models/watch.dart';
import 'package:me_phim/services/source/source_registry.dart';
import 'package:me_phim/services/sources/youtube/youtube_backend.dart';
import 'package:me_phim/services/watch_progress.dart';
import 'package:me_phim/services/youtube_parts.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Nguồn khoá tập theo id (YouTube): phần cũ tìm thêm chèn lên đầu làm số thứ
/// tự trôi, nên tiến độ và "Đang xem" phải bám id video.
Future<WatchProgressStore> _store() async {
  SharedPreferences.resetStatic();
  SharedPreferences.setMockInitialValues({});
  return WatchProgressStore(await SharedPreferences.getInstance());
}

Episode _part(String id, int index) =>
    Episode(id: id, movieId: 's', season: 1, index: index, name: 'Phần $index');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('tiến độ YouTube bám id video, không bám số thứ tự', () async {
    final s = await _store();
    // Hôm qua: "Phần 6 · P4" (video v2) là phần thứ 2 của bộ.
    await s.save(
      kYouTubeAiSource,
      movieId: 's',
      season: 1,
      episodeIndex: 2,
      episodeId: kYouTubeAiSource.capabilities.episodeIdOf(_part('v2', 2)),
      positionMs: 30,
      durationMs: 100,
    );

    // Hôm nay tìm thêm 10 phần cũ: v2 thành phần 12, phần 2 là video khác.
    final progressOf = s.progressOf(kYouTubeAiSource, 's');
    expect(progressOf(_part('v2', 12)), 0.3);
    expect(progressOf(_part('cu', 2)), 0, reason: 'phần 2 mới chưa xem');
  });

  test(
    'nguồn khác vẫn khoá theo số thứ tự (id khác nhau giữa server)',
    () async {
      final s = await _store();
      final source = SourceRegistry.fallback;
      expect(source.capabilities.episodeKeyById, isFalse);
      await s.save(
        source,
        movieId: 'm',
        season: 1,
        episodeIndex: 3,
        episodeId: source.capabilities.episodeIdOf(_part('sv1-ep3', 3)),
        positionMs: 50,
        durationMs: 100,
      );
      expect(s.progressOf(source, 'm')(_part('sv2-ep3', 3)), 0.5);
      expect(s.movieProgress(source, 'm').keys, ['1:3']);
    },
  );

  test('cắt bảng giữ nguyên khoá id', () async {
    final s = await _store();
    for (var i = 0; i < 301; i++) {
      await s.save(
        kYouTubeAiSource,
        movieId: 'm$i',
        season: 1,
        episodeIndex: 1,
        episodeId: 'v$i',
        positionMs: 1,
        durationMs: 2,
      );
    }
    final last = s.spot(
      kYouTubeAiSource,
      movieId: 'm300',
      season: 1,
      episodeIndex: 99,
      episodeId: 'v300',
    );
    expect(last?.positionMs, 1);
  });

  group('Watch.episodeId', () {
    const movie = Movie(id: 's', title: 'Bộ', slug: 's');

    test('lưu/đọc lại và mở player bằng id tập', () {
      const w = Watch(
        movie: movie,
        season: 1,
        episodeIndex: 2,
        episodeId: 'v2',
      );
      final back = Watch.fromStore(w.toStore());
      expect(back.episodeId, 'v2');
      expect(back.toEpisode().id, 'v2');
    });

    test('thẻ ghi tên phần, không ghi "Tập N" đã trôi', () {
      const ep = Episode(
        id: 'v2',
        movieId: 's',
        season: 1,
        index: 9,
        name: 'Phần 5 · P10',
      );
      final w = Watch(
        movie: movie,
        season: 1,
        episodeIndex: ep.index,
        episodeId: kYouTubeAiSource.capabilities.episodeIdOf(ep),
        episodeName: kYouTubeAiSource.capabilities.episodeNameOf(ep),
      );
      final back = Watch.fromStore(w.toStore());
      expect(back.episodeLabel, 'Phần 5 · P10');
      expect(back.toEpisode().name, 'Phần 5 · P10');
    });

    test('nguồn khoá số thứ tự -> vẫn "Tập N", không lưu tên', () {
      const ep = Episode(
        id: 'sv1',
        movieId: 'm',
        season: 1,
        index: 3,
        name: '03',
      );
      final caps = SourceRegistry.fallback.capabilities;
      final w = Watch(
        movie: movie,
        season: 1,
        episodeIndex: 3,
        episodeName: caps.episodeNameOf(ep),
      );
      expect(w.toStore().containsKey('episodeName'), isFalse);
      expect(w.episodeLabel, 'Tập 3');
    });

    test('bản ghi cũ không có id -> rỗng, mở theo số thứ tự', () {
      final old = const Watch(
        movie: movie,
        season: 1,
        episodeIndex: 2,
      ).toStore();
      expect(old.containsKey('episodeId'), isFalse);
      expect(Watch.fromStore(old).toEpisode().id, isEmpty);
    });
  });

  test('màn phát khớp phần theo id trước, số thứ tự sau', () {
    final parts = [for (var i = 1; i <= 12; i++) _part('v${13 - i}', i)];
    // "Đang xem" nhớ v2 ở số thứ tự cũ 2 -> phải ra phần 11 (id v2).
    final byId = YouTubeParts.match(parts, _part('v2', 2));
    expect((byId.index, byId.id), (11, 'v2'));
    // Bản ghi cũ không id -> đành theo số thứ tự.
    final legacy = YouTubeParts.match(
      parts,
      const Episode(movieId: 's', season: 1, index: 2, name: ''),
    );
    expect(legacy.id, 'v11');
  });
}
