import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:me_phim/models/movie.dart';
import 'package:me_phim/pages/detail_page.dart';
import 'package:me_phim/services/movie_api.dart';
import 'package:me_phim/services/aggregate/source_api_pool.dart';
import 'package:me_phim/services/prefs.dart';
import 'package:me_phim/services/sources/episodate/episodate_backend.dart';

/// Trang chi tiết của nguồn metadata (Episodate, `streams:false`) phải **ẩn**
/// nút phát và không hiện danh sách tập — chỉ còn thông tin phim.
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
      id: 'breaking-bad',
      slug: 'breaking-bad',
      title: 'Breaking Bad',
      description: 'A chemistry teacher turns to crime.',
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

  testWidgets('nguồn streams:false → ẩn play bar + danh sách tập', (
    tester,
  ) async {
    await pumpDetail(tester, kEpisodateSource);

    // Không có nút phát "Xem ngay" (play bar ghim đáy).
    expect(find.widgetWithText(FilledButton, 'Xem ngay'), findsNothing);
    expect(find.byIcon(Icons.play_arrow_rounded), findsNothing);
    // Không hiện tiêu đề danh sách tập.
    expect(find.text('Danh sách tập'), findsNothing);
    // Thông tin phim vẫn hiện.
    expect(find.textContaining('A chemistry teacher'), findsOneWidget);
  });
}
