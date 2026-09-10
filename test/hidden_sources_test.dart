import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:me_phim/pages/source_page.dart';
import 'package:me_phim/services/movie_api.dart';
import 'package:me_phim/services/backup.dart';
import 'package:me_phim/services/prefs.dart';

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

  /// Trộn theo dấu thời gian **từng nguồn** — chạy ở mọi lượt nhập file, kể cả
  /// khi người dùng không tick "lấy cả tuỳ chọn".
  group('đồng bộ nguồn đã giấu', () {
    /// Gói sao lưu như máy kia xuất ra.
    Map<String, dynamic> pack(
      List<String> ids, [
      Map<String, int> at = const {},
    ]) => {
      'app': 'me-phim',
      'version': 1,
      'settings': {'hiddenSources': ids, 'hiddenSourcesAt': at},
    };

    test('xuất file có kèm dấu thời gian', () async {
      final p = await _prefs();
      await p.setSourceHidden(ghost, true);
      final at = p.exportSettings()['hiddenSourcesAt'] as Map<String, int>;
      expect(at[ghost], greaterThan(0));
    });

    test('nhận nguồn máy kia đã giấu dù không lấy tuỳ chọn', () async {
      // Nguồn chết là chết ở mọi máy — khác với bộ lọc hay độ phát.
      final p = await _prefs();
      final report = await BackupService(p).import(pack([ghost], {ghost: 100}));
      expect(p.hiddenSources, {ghost});
      expect(report.hiddenSources, 1);
      expect(report.summary, contains('1 nguồn đã ẩn'));
    });

    test('hai máy giấu hai nguồn khác nhau thì giữ cả hai', () async {
      final p = await _prefs();
      await p.setSourceHidden(ghost, true);
      await BackupService(p).import(pack(['nguon-khac'], {'nguon-khac': 100}));
      expect(p.hiddenSources, {ghost, 'nguon-khac'});
    });

    test('vừa hiện lại ở máy này thì file cũ không giấu lại được', () async {
      // Đây là chỗ "trộn kiểu hợp hai tập" hỏng: máy kia vẫn đang giấu nguồn đó
      // nên lượt sau nó giấu lại, người dùng không bao giờ bỏ giấu được.
      final p = await _prefs();
      await p.setSourceHidden(ghost, true);
      final hiddenAt = p.hiddenSourcesAt[ghost]!;
      await p.setSourceHidden(ghost, false);

      await BackupService(p).import(pack([ghost], {ghost: hiddenAt}));
      expect(p.hiddenSources, isEmpty);
    });

    test('máy kia ra tay sau thì máy kia thắng', () async {
      final p = await _prefs();
      await p.setSourceHidden(ghost, true);
      await p.setSourceHidden(ghost, false);
      final later = p.hiddenSourcesAt[ghost]! + 1000;

      await BackupService(p).import(pack([ghost], {ghost: later}));
      expect(p.hiddenSources, {ghost});
    });

    test('file của bản app cũ vẫn giấu được thứ chưa đụng', () async {
      final p = await _prefs();
      await BackupService(p).import(pack([ghost]));
      expect(p.hiddenSources, {ghost});
    });

    test('file của bản app cũ không lôi lại thứ vừa hiện lại', () async {
      final p = await _prefs();
      await p.setSourceHidden(ghost, true);
      await p.setSourceHidden(ghost, false);
      await BackupService(p).import(pack([ghost]));
      expect(p.hiddenSources, isEmpty);
    });

    test('nhập lại đúng file đó thì không đổi gì thêm', () async {
      final p = await _prefs();
      final data = pack([ghost], {ghost: 100});
      expect((await BackupService(p).import(data)).hiddenSources, 1);
      expect((await BackupService(p).import(data)).hiddenSources, 0);
      expect(p.hiddenSources, {ghost});
    });

    test('nhánh đè cũng đặt dấu cho lượt nhập sau', () async {
      // Không có dấu thì lượt "đè" thua ngay lượt nhập kế: file của máy kia còn
      // giữ dấu cũ và sẽ kéo nguyên trạng thái cũ trở lại.
      final p = await _prefs();
      await BackupService(p).import(pack([ghost]), restoreSettings: true);
      expect(p.hiddenSourcesAt[ghost], greaterThan(0));
    });
  });

  group('màn Nguồn', () {
    testWidgets('nguồn đang dùng không có nút ẩn', (tester) async {
      // Ẩn nốt nguồn đang dùng là tự nhốt mình: dòng đang chọn biến mất và
      // không còn đường đổi sang nguồn khác. Khi có TỪ 2 nguồn trở lên, các
      // nguồn còn lại vẫn phải có nút ẩn — chỉ dòng đang dùng là không.
      // Viewport cao để mọi dòng nguồn được dựng hết (ListView duyệt lazy theo
      // màn hình — dòng ngoài viewport không có trong cây nên đếm thiếu nút).
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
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
      expect(find.textContaining('Đang tắt'), findsNothing);

      // Đếm nút tắt: chỉ những nguồn KHÔNG đang dùng mới có cái đó.
      final hideButtons = find.byTooltip(
        'Tắt — bỏ nguồn này khỏi trang chủ và tìm kiếm',
      );
      expect(hideButtons, findsNWidgets(SourceRegistry.all.length - 1));
      // Dòng đang dùng nằm đúng dòng đầu, không kèm nút ẩn.
      final currentRow = tester.widget<Row>(
        find
            .ancestor(of: find.text(current.label), matching: find.byType(Row))
            .first,
      );
      expect(
        find.descendant(of: find.byWidget(currentRow), matching: hideButtons),
        findsNothing,
      );
    });
  });
}
