import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:me_phim/pages/source_page.dart';
import 'package:me_phim/services/movie_api.dart';
import 'package:me_phim/services/prefs.dart';
import 'package:me_phim/services/source/source_registry.dart';

Future<Prefs> _prefs() async {
  SharedPreferences.setMockInitialValues({});
  return Prefs.load();
}

/// Nguồn phim là site ngoài: có site chết hẳn, có site đổi tên miền rồi không
/// bao giờ trả dữ liệu nữa. Người dùng giấu chúng đi cho gọn — nên hai điều
/// phải đúng tuyệt đối: **giấu được thứ chết**, và **không bao giờ tự nhốt
/// mình** vào danh sách rỗng hay một nguồn đang dùng mà không thấy đâu.
///
/// Catalog hiện chỉ có một nguồn nên phần lớn test chạy ở tầng [Prefs] với id
/// của nguồn đã bị gỡ — đúng thứ còn sót lại trong máy người dùng thật.
void main() {
  final current = SourceRegistry.fallback;
  const ghost = 'nguon-da-go';

  group('giấu / hiện lại nguồn', () {
    test('mặc định không giấu gì', () async {
      final p = await _prefs();
      expect(p.hiddenSources, isEmpty);
      expect(p.visibleSources.length, SourceRegistry.all.length);
    });

    test('giấu rồi hiện lại là một vòng tròn khép kín', () async {
      final p = await _prefs();
      expect(await p.setSourceHidden(ghost, true), isTrue);
      expect(p.hiddenSources, {ghost});

      expect(await p.setSourceHidden(ghost, false), isTrue);
      expect(p.hiddenSources, isEmpty);
    });

    test('giấu hai lần liên tiếp không ghi thêm gì', () async {
      final p = await _prefs();
      expect(await p.setSourceHidden(ghost, true), isTrue);
      expect(await p.setSourceHidden(ghost, true), isFalse);
      expect(p.hiddenSources, {ghost});
    });

    test('hiện lại nguồn vốn không bị giấu là không-làm-gì', () async {
      final p = await _prefs();
      expect(await p.setSourceHidden(ghost, false), isFalse);
      expect(p.hiddenSources, isEmpty);
    });

    test('không giấu được nguồn đang dùng', () async {
      final p = await _prefs();
      await p.saveSource(current);
      expect(await p.setSourceHidden(current.id, true), isFalse);
      expect(p.hiddenSources, isEmpty);
      expect(p.visibleSources.map((s) => s.id), contains(current.id));
    });

    test('luôn còn ít nhất một nguồn hiện ra dù giấu sạch', () async {
      // Xảy ra thật khi phục hồi sao lưu của máy khác: file đó giấu đúng nguồn
      // máy này đang chạy. Nghe theo là hết đường đổi nguồn.
      final p = await _prefs();
      await p.saveSource(current);
      await p.restoreSettings({
        'hiddenSources': [for (final s in SourceRegistry.all) s.id],
      });
      expect(p.visibleSources.map((s) => s.id), [current.id]);
    });
  });

  group('sao lưu', () {
    test('xuất kèm danh sách đã giấu, sắp xếp ổn định', () async {
      final p = await _prefs();
      await p.setSourceHidden('z-$ghost', true);
      await p.setSourceHidden('a-$ghost', true);
      expect(p.exportSettings()['hiddenSources'], ['a-$ghost', 'z-$ghost']);
    });

    test('nhập ghi đè danh sách đã giấu', () async {
      final p = await _prefs();
      await p.setSourceHidden(ghost, true);
      await p.restoreSettings({
        'hiddenSources': ['khac-$ghost'],
      });
      expect(p.hiddenSources, {'khac-$ghost'});
    });

    test('file cũ không có khoá thì giữ nguyên cái đang có', () async {
      final p = await _prefs();
      await p.setSourceHidden(ghost, true);
      await p.restoreSettings({});
      expect(p.hiddenSources, {ghost});
    });

    test('bỏ id rỗng và id trùng trong file sao lưu', () async {
      final p = await _prefs();
      await p.restoreSettings({
        'hiddenSources': [ghost, '  ', ghost, ''],
      });
      expect(p.hiddenSources, {ghost});
    });
  });

  group('màn Nguồn', () {
    testWidgets('nguồn đang dùng không có nút ẩn', (tester) async {
      // Ẩn nốt nguồn đang dùng là tự nhốt mình: dòng đang chọn biến mất và
      // không còn đường đổi sang nguồn khác.
      final prefs = await _prefs();
      await prefs.saveSource(current);
      await tester.pumpWidget(
        MaterialApp(
          home: SourcePage(
            api: MovieApi(source: prefs.source),
            prefs: prefs,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text(current.label), findsOneWidget);
      expect(find.byTooltip('Ẩn nguồn này khỏi danh sách'), findsNothing);
      expect(find.textContaining('Đang ẩn'), findsNothing);
    });
  });
}
