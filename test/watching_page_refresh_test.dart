import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:me_phim/models/movie.dart';
import 'package:me_phim/models/watch.dart';
import 'package:me_phim/pages/watching_page.dart';
import 'package:me_phim/services/aggregate/source_api_pool.dart';
import 'package:me_phim/services/movie_api.dart';
import 'package:me_phim/services/prefs.dart';
import 'package:me_phim/utils/route_observer.dart';

Movie _movie(String id, {int episodes = 10}) => Movie(
  id: id,
  slug: id,
  title: 'Phim $id',
  type: 2,
  episodeCurrent: episodes,
);

Future<void> _record(Prefs prefs, String source, String id, int episode) =>
    prefs.localWatching.record(
      source,
      watch: Watch(
        movie: _movie(id),
        season: 1,
        episodeIndex: episode,
        positionMs: 1000,
        durationMs: 10000,
        updatedAt: DateTime.now(),
        source: source,
      ),
    );

void main() {
  // Player ghi tiến độ mỗi 5 giây vào `LocalWatchingStore` trong lúc phát. Tab
  // "Đang xem" nằm ngay dưới route player, nên lúc back ra nó phải hiện đúng
  // tập vừa xem — không phải bản chụp lúc mở tab.
  testWidgets('Đang xem: quay lại từ player -> hàng phim hiện tập mới nhất', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    SharedPreferences.setMockInitialValues({});
    final prefs = await Prefs.load();
    final api = MovieApi(source: prefs.source);
    addTearDown(api.dispose);
    final source = prefs.source.id;

    await _record(prefs, source, 'x', 1);

    final navKey = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navKey,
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

    expect(find.text('Tập 1'), findsOneWidget);

    // Mở player (route che lên tab), player ghi tiến độ tập 7, rồi back ra.
    unawaited(
      navKey.currentState!.push(
        MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: Text('player')),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await _record(prefs, source, 'x', 7);

    navKey.currentState!.pop();
    await tester.pumpAndSettle();

    expect(find.text('Tập 7'), findsOneWidget);
    expect(find.text('Tập 1'), findsNothing);
  });
}
