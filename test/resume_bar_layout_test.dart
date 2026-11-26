import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:me_phim/models/movie.dart';
import 'package:me_phim/models/watch.dart';
import 'package:me_phim/services/prefs.dart';
import 'package:me_phim/theme/app_theme.dart';
import 'package:me_phim/widgets/resume_bar.dart';

/// Thanh "Tiếp tục xem" phải dựng được với **theme thật** ở cỡ điện thoại.
///
/// Theme cho FilledButton `minimumSize: Size.fromHeight(44)` (rộng vô hạn);
/// nút "Xem tiếp" nằm trong `Row` từng nổ layout — debug báo lỗi, bản release
/// trắng cả trang chi tiết của mọi phim đang xem dở.
void main() {
  testWidgets('ResumeBar dựng được trong theme thật, không nổ layout', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await Prefs.load();
    const movie = Movie(id: 'm1', slug: 'm1', title: 'Phàm Nhân Tu Tiên');
    await prefs.localWatching.record(
      'ophim',
      watch: Watch(
        movie: movie,
        season: 1,
        episodeIndex: 3,
        positionMs: 60000,
        durationMs: 1200000,
        updatedAt: DateTime(2026, 11, 26),
        source: 'ophim',
      ),
    );
    tester.view
      ..physicalSize = const Size(390, 844)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: ResumeBar(
                  prefs: prefs,
                  movie: movie,
                  sourceId: 'ophim',
                  refresh: ValueNotifier(0),
                  onResume: (_) {},
                  onRestart: () {},
                ),
              ),
            ],
          ),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
    expect(find.text('Xem tiếp'), findsOneWidget);
  });
}
