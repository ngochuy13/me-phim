import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:me_phim/models/movie.dart';
import 'package:me_phim/models/watch.dart';
import 'package:me_phim/services/local_watching.dart';
import 'package:me_phim/services/movie_api.dart';

Future<LocalWatchingStore> _store() async {
  SharedPreferences.setMockInitialValues({});
  return LocalWatchingStore(await SharedPreferences.getInstance());
}

Movie _movie(String id, {int episodes = 10}) => Movie(
  id: id,
  slug: id,
  title: 'Phim $id',
  type: 2,
  episodeCurrent: episodes,
);

Future<void> _watch(
  LocalWatchingStore store,
  String source,
  String id, {
  int episode = 1,
  int episodes = 10,
}) => store.record(
  source,
  watch: Watch(
    movie: _movie(id, episodes: episodes),
    season: 1,
    episodeIndex: episode,
    updatedAt: DateTime.now(),
    source: source,
  ),
);

/// Ẩn thay cho xoá: danh sách "Đang xem" gom cả trăm phim của nhiều nguồn, xem
/// thử một tập rồi bỏ là chuyện thường. Xoá hẳn thì máy kia dựng phim đó dậy ở
/// vòng đồng bộ sau — nên phải là *ẩn có dấu thời gian*, và luôn lấy lại được.
void main() {
  final a = SourceRegistry.fallback.id;

  test('ẩn -> rời danh sách nhưng tiến độ còn nguyên', () async {
    final s = await _store();
    await _watch(s, a, 'x', episode: 4);

    expect(await s.setHidden(a, 'x', true), isTrue);

    expect(s.all(), isEmpty);
    expect(s.hiddenCount, 1);
    expect(s.hiddenList().single.movie.id, 'x');
    expect(s.all(includeHidden: true).single.episodeIndex, 4);
  });

  test('hiện lại -> quay về danh sách', () async {
    final s = await _store();
    await _watch(s, a, 'x');
    await s.setHidden(a, 'x', true);

    expect(await s.setHidden(a, 'x', false), isTrue);
    expect(s.all(), hasLength(1));
    expect(s.hiddenCount, 0);
  });

  test('ẩn phim không có trong kho / ẩn hai lần -> không đổi gì', () async {
    final s = await _store();
    await _watch(s, a, 'x');

    expect(await s.setHidden(a, 'không-có', true), isFalse);
    await s.setHidden(a, 'x', true);
    expect(await s.setHidden(a, 'x', true), isFalse);
  });

  test('chấm đỏ "tập mới" không đếm phim đã ẩn', () async {
    final s = await _store();
    await _watch(s, a, 'x', episodes: 10);
    await s.setHidden(a, 'x', true);
    await s.noteLatest(a, 'x', 14);

    expect(s.all(includeHidden: true).single.freshEpisodes, 4);
    expect(s.freshCount, 0);
  });

  test('lượt soát tập mới bỏ qua phim đã ẩn', () async {
    final s = await _store();
    await _watch(s, a, 'x');
    await _watch(s, a, 'y');
    await s.setHidden(a, 'x', true);

    final due = s.dueForCheck(ttl: const Duration(hours: 1));
    expect(due.map((w) => w.movie.id), ['y']);
  });

  test('xem lại phim đã ẩn -> tự hiện lại', () async {
    final s = await _store();
    await _watch(s, a, 'x', episode: 2);
    await s.setHidden(a, 'x', true);

    await _watch(s, a, 'x', episode: 5);

    expect(s.hiddenCount, 0);
    expect(s.all().single.episodeIndex, 5);
  });

  test('máy kia ẩn -> máy này ẩn theo, tiến độ vẫn tiến', () async {
    final s = await _store();
    await _watch(s, a, 'x', episode: 2);

    // Gói từ máy kia: xem xa hơn *và* đã giấu phim này.
    final remote = [
      {
        ...s.exportRaw().single,
        'episodeIndex': 9,
        'updatedAt': DateTime.now()
            .add(const Duration(minutes: 5))
            .toIso8601String(),
        'hidden': true,
        'hiddenAt': DateTime.now().millisecondsSinceEpoch + 1000,
      },
    ];

    expect(await s.mergeRaw(remote), 1);

    // Hai trục độc lập: cờ giấu theo máy kia, tiến độ cũng theo máy kia.
    expect(s.hiddenCount, 1);
    expect(s.all(includeHidden: true).single.episodeIndex, 9);
  });

  test('vừa hiện lại ở máy này -> gói cũ của máy kia không giấu lại', () async {
    final s = await _store();
    await _watch(s, a, 'x');
    await s.setHidden(a, 'x', true);
    // Bản máy kia chụp lúc còn đang giấu.
    final stale = [...s.exportRaw()];
    await s.setHidden(a, 'x', false);

    await s.mergeRaw(stale);

    expect(s.hiddenCount, 0);
    expect(s.all(), hasLength(1));
  });
}
