import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:me_phim/models/movie.dart';
import 'package:me_phim/pages/detail_page.dart';
import 'package:me_phim/services/movie_api.dart';
import 'package:me_phim/services/aggregate/source_api_pool.dart';
import 'package:me_phim/services/prefs.dart';
import 'package:me_phim/services/sources/anilist/anilist_backend.dart';

/// Trang chi tiết của nguồn metadata (AniList, `streams:false`) phải **ẩn** nút
/// phát — chỉ còn thông tin phim (giống kitsu_detail_page_test).
void main() {
  Future<Prefs> prefs() async {
    SharedPreferences.setMockInitialValues({});
    return Prefs.load();
  }

  Future<void> pumpDetail(WidgetTester tester, MovieSource source) async {
    tester.view.physicalSize = const Size(440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final api = MovieApi(source: source);
    addTearDown(api.dispose);
    final movie = Movie(
      id: '20',
      slug: '20',
      title: 'NARUTO',
      description: 'A hyperactive knuckle-headed ninja lives in Konoha.',
      type: 2,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: DetailPage(
          api: api,
          pool: SourceApiPool(primary: api),
          prefs: await prefs(),
          movie: movie,
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('nguồn streams:false → ẩn play bar (nút phát)', (tester) async {
    await pumpDetail(tester, kAnilistSource);

    // Không có nút phát "Xem ngay" (play bar ghim đáy) & icon phát.
    expect(find.widgetWithText(FilledButton, 'Xem ngay'), findsNothing);
    expect(find.byIcon(Icons.play_arrow_rounded), findsNothing);
    // Thông tin phim vẫn hiện.
    expect(
      find.textContaining('A hyperactive knuckle-headed ninja'),
      findsOneWidget,
    );
  });
}
