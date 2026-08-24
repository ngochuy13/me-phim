import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:me_phim/main.dart';
import 'package:me_phim/services/movie_api.dart';
import 'package:me_phim/services/prefs.dart';

void main() {
  testWidgets('App boots with 3 navigation destinations', (tester) async {
    // SharedPreferences chưa có gì -> nguồn fallback, chưa có lịch sử xem.
    SharedPreferences.setMockInitialValues({});
    final prefs = await Prefs.load();
    final api = MovieApi(source: prefs.source);

    await tester.pumpWidget(MePhimApp(prefs: prefs, api: api));
    await tester.pump();

    // Thanh điều hướng có đủ 3 tab.
    expect(find.byType(NavigationDestination), findsNWidgets(3));
  });
}
