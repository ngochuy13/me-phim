import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:me_phim/utils/responsive.dart';

void main() {
  group('Breakpoints.movieColumns', () {
    test('điện thoại luôn 2 cột, kể cả màn rất hẹp', () {
      for (final w in [320.0, 360.0, 390.0, 430.0, 700.0]) {
        expect(Breakpoints.movieColumns(w), 2, reason: 'tại $w');
      }
    });

    test('càng rộng càng nhiều cột, cap cứng ở 4', () {
      expect(Breakpoints.movieColumns(820), 3);
      expect(Breakpoints.movieColumns(1200), 4);
      // Poster phim dọc hơn bìa truyện: quá 4 cột là ô nhỏ xíu, nên màn siêu
      // rộng vẫn giữ 4 chứ không chia tiếp.
      expect(Breakpoints.movieColumns(2560), 4);
    });

    test('không tụt lùi khi bề rộng tăng', () {
      var last = 0;
      for (final w in [320.0, 520.0, 820.0, 1080.0, 1200.0, 1920.0]) {
        final c = Breakpoints.movieColumns(w);
        expect(c, greaterThanOrEqualTo(last), reason: 'tại $w');
        last = c;
      }
    });
  });

  testWidgets('ContentWidth kẹp bề rộng và canh giữa trên màn rộng', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(2000, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      const MaterialApp(
        home: ContentWidth(maxWidth: 1200, child: SizedBox.expand()),
      ),
    );

    expect(tester.getSize(find.byType(SizedBox)).width, 1200);
  });

  testWidgets('ContentWidth không ép hẹp thêm trên điện thoại', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      const MaterialApp(
        home: ContentWidth(maxWidth: 1200, child: SizedBox.expand()),
      ),
    );

    expect(tester.getSize(find.byType(SizedBox)).width, 400);
  });
}
