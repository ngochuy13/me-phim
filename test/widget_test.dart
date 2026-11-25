import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:me_phim/main.dart';
import 'package:me_phim/services/aggregate/source_api_pool.dart';
import 'package:me_phim/services/movie_api.dart';
import 'package:me_phim/services/prefs.dart';

void main() {
  testWidgets('App boots with 5 navigation destinations', (tester) async {
    // Ép cửa sổ hẹp (điện thoại) để shell hiện thanh điều hướng dưới.
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    // SharedPreferences chưa có gì -> nguồn fallback, chưa có lịch sử xem.
    SharedPreferences.setMockInitialValues({});
    final prefs = await Prefs.load();
    final api = MovieApi(source: prefs.source);

    await tester.pumpWidget(
      MePhimApp(
        prefs: prefs,
        api: api,
        pool: SourceApiPool(primary: api),
      ),
    );
    await tester.pump();

    // Thanh điều hướng có đủ 5 tab (Phim mới, Hoạt hình AI, Đang xem, Nguồn,
    // Cài đặt).
    expect(find.byType(NavigationDestination), findsNWidgets(5));
  });
}
