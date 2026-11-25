import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:me_phim/models/movie.dart';
import 'package:me_phim/models/watch.dart';
import 'package:me_phim/pages/watching_page.dart';
import 'package:me_phim/services/aggregate/source_api_pool.dart';
import 'package:me_phim/services/movie_api.dart';
import 'package:me_phim/services/prefs.dart';
import 'package:me_phim/theme/glass_card.dart';
import 'package:me_phim/utils/route_observer.dart';
import 'package:me_phim/widgets/pill_choice.dart';

Future<void> _record(Prefs prefs, String source, String id) =>
    prefs.localWatching.record(
      source,
      watch: Watch(
        movie: Movie(id: id, slug: id, title: 'Phim $id', type: 2),
        season: 1,
        episodeIndex: 1,
        positionMs: 1000,
        durationMs: 10000,
        updatedAt: DateTime.now(),
        source: source,
      ),
    );

void main() {
  // Thanh sắp xếp chỉ hiện khi có từ 2 phim — test cũ chỉ ghi 1 phim nên chưa
  // bao giờ dựng nó. Trên iPhone: header báo "5 phim" mà danh sách trắng trơn.
  testWidgets('Đang xem: nhiều phim, nhiều nguồn -> hiện đủ các hàng', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    SharedPreferences.setMockInitialValues({});
    final prefs = await Prefs.load();
    final api = MovieApi(source: prefs.source);
    addTearDown(api.dispose);

    final a = SourceRegistry.all[0].id;
    final b = SourceRegistry.all[3].id;
    for (final (src, id) in [
      (a, '1'),
      (a, '2'),
      (b, '3'),
      (b, '4'),
      (a, '5'),
    ]) {
      await _record(prefs, src, id);
    }

    await tester.pumpWidget(
      MaterialApp(
        navigatorObservers: [appRouteObserver],
        home: WatchingPage(
          api: api,
          pool: SourceApiPool(primary: api),
          prefs: prefs,
          refreshTrigger: ValueNotifier(0),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('5 phim'), findsOneWidget);
    expect(find.text('Mới xem'), findsOneWidget);
    // Hàng mới nhất phải nằm trong màn hình, bấm được — không bị đẩy ra ngoài.
    expect(find.text('Phim 5').hitTestable(), findsOneWidget);
    // Dải pill tràn qua lề list nhưng pill đầu vẫn thẳng mép với hàng phim.
    expect(
      tester.getTopLeft(find.byType(PillChoice).first).dx,
      tester.getTopLeft(find.byType(GlassCard).first).dx,
    );
  });
}
