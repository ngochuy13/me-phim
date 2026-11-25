import 'package:flutter_test/flutter_test.dart';

import 'package:me_phim/models/category.dart';
import 'package:me_phim/services/aggregate/home_scope.dart';
import 'package:me_phim/services/movie_api.dart';

import 'aggregate_test.dart' show fakeSource;

MovieSource _src(String id, SourceCapabilities can) => MovieSource(
  id: id,
  label: id,
  host: '$id.test',
  description: '',
  capabilities: can,
  build: () => throw UnimplementedError(),
);

/// Menu "Nguồn" của trang chủ: "Tất cả" gom nhóm trộn, chọn một nguồn thì chỉ
/// còn nguồn đó — và điều khiển lọc đi theo đúng nhóm đang gom.
void main() {
  final play = fakeSource('play', streams: true);
  final ai = fakeSource('ai', streams: true);
  final meta = fakeSource('meta', streams: false);

  HomeScope scope(String onlyId) =>
      HomeScope(active: [play, ai, meta], mixed: [play, meta], onlyId: onlyId);

  group('HomeScope', () {
    test('"Tất cả" gom nhóm trộn, menu chỉ có nguồn phát được', () {
      final s = scope('');

      expect(s.only, isNull);
      expect(s.feed, [play, meta]);
      expect(s.choices, [
        play,
        ai,
      ], reason: 'chọn riêng nguồn metadata là ra trang chủ trống');
    });

    test('chọn một nguồn -> chỉ gom nguồn đó, kể cả nguồn có tab riêng', () {
      final s = scope('').select(ai);

      expect(s.only, ai);
      expect(s.feed, [ai]);
      expect(scope('').select(ai).select(null).feed, [play, meta]);
    });

    test('id đã lưu trỏ vào nguồn tắt/không phát được -> về "Tất cả"', () {
      expect(scope('gone').only, isNull);
      expect(scope('meta').only, isNull);
      expect(scope('').select(meta).only, isNull);
      expect(scope('ai').only, ai, reason: 'id hợp lệ thì khôi phục được');
    });
  });

  group('bộ lọc theo khả năng của nhóm nguồn', () {
    const bare = SourceCapabilities(
      hasSeries: false,
      categoryFilter: false,
      countryFilter: false,
      yearFilter: false,
      sorts: [SortOption.latest],
    );
    const rich = SourceCapabilities();

    test('gộp khả năng: có nguồn làm được là hiện điều khiển', () {
      final can = SourceCapabilitiesUnion.of([bare, rich]);

      expect(can.categoryFilter, isTrue);
      expect(can.sorts, SortOption.values);
      expect(SourceCapabilitiesUnion.of([bare]).hasAnyFilter, isFalse);
    });

    test('đổi sang nguồn không hỗ trợ -> bỏ phần lọc nó không làm được', () {
      const category = Category(id: 'c', name: 'Hành động', slug: 'hanh-dong');
      const f = MovieFilter(
        sort: SortOption.mostViewed,
        category: category,
        year: 2024,
        type: 2,
      );

      final kept = f.supportedBy(rich);
      final cut = f.supportedBy(bare);

      expect(kept.category, category);
      expect(kept.year, 2024);
      expect(cut.sort, SortOption.latest);
      expect(cut.category, kAllCategories);
      expect(cut.country, kAllCountries);
      expect(cut.year, 0);
      expect(cut.type, 0);
    });

    test('scope dùng khả năng của đúng nguồn đang lọc', () {
      final a = _src('a', bare);
      final b = _src('b', rich);
      final s = HomeScope(active: [a, b], mixed: [a, b], onlyId: 'a');

      expect(s.can.categoryFilter, isFalse);
      expect(s.select(null).can.categoryFilter, isTrue);
    });
  });
}
