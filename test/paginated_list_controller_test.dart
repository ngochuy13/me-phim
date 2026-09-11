import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:me_phim/widgets/paginated_list_controller.dart';

/// Loader trả sẵn từng trang theo kịch bản; ghi lại thứ tự trang được hỏi.
class _Pages {
  _Pages(this.pages);

  final Map<int, List<String>> pages;
  final List<int> asked = [];

  Future<List<String>> load(int page) async {
    asked.add(page);
    return pages[page] ?? const [];
  }
}

PaginatedListController<String> _controller(
  PaginatedPageLoader<String> load, {
  bool dedup = true,
}) {
  final c = PaginatedListController<String>(
    loadPage: load,
    idOf: dedup ? (s) => s : null,
  );
  addTearDown(c.dispose);
  return c;
}

void main() {
  test(
    'cộng dồn theo thứ tự; lượt ngắn chưa phải hết, lượt rỗng mới là hết',
    () async {
      // Lượt ngắn là chuyện thường: trang chủ gom đa nguồn lọc bỏ phim chưa xem
      // được, lượt 24 phim thô còn lại 12. Từng coi "ngắn hơn 20" là hết nên lưới
      // đóng dấu "— Đã hết 12 phim —" trong khi các nguồn còn cả kho.
      final src = _Pages({
        1: ['a', 'b'],
        2: ['c'],
      });
      final c = _controller(src.load);

      await c.loadMore();
      await c.loadMore();
      expect(c.items, ['a', 'b', 'c']);
      expect(c.hasMore, isTrue);

      await c.loadMore(); // trang 3 rỗng
      expect(c.hasMore, isFalse);

      await c.loadMore();
      expect(src.asked, [
        1,
        2,
        3,
      ], reason: 'hết rồi thì không hỏi thêm trang nữa');
    },
  );

  test('mục trùng giữa hai trang chỉ hiện một lần', () async {
    final src = _Pages({
      1: ['a', 'b'],
      2: ['b', 'c'],
    });
    final c = _controller(src.load);

    await c.loadMore();
    await c.loadMore();
    expect(c.items, ['a', 'b', 'c']);
  });

  test(
    'nguồn quay vòng về trang đầu -> coi như hết, không lặp vô tận',
    () async {
      // Nhiều nguồn phim trả lại đúng trang 1 khi vượt quá số trang thật.
      final src = _Pages({
        1: ['a', 'b'],
        2: ['a', 'b'],
      });
      final c = _controller(src.load);

      await c.loadMore();
      await c.loadMore();
      expect(c.items, ['a', 'b']);
      expect(
        c.hasMore,
        isFalse,
        reason: 'trang đầy nhưng không có mục mới nào -> đã quay vòng',
      );
    },
  );

  group('lỗi tải thêm', () {
    test('giữ lỗi lại, không gọi lại API hỏng mỗi lần chạm đáy', () async {
      var calls = 0;
      final c = _controller((page) async {
        calls++;
        if (page == 1) return ['a', 'b'];
        throw StateError('mạng hỏng');
      });

      await c.loadMore();
      await c.loadMore();
      expect(c.error, isA<StateError>());
      expect(calls, 2);

      // Đây là lỗi cũ: chạm đáy lại gọi lại, spinner quay mãi trong im lặng.
      await c.loadMore();
      await c.loadMore();
      expect(calls, 2, reason: 'chỉ retryMore mới được mở lại');

      // Mục đã tải giữ nguyên — lỗi trang 2 không được xoá trang 1.
      expect(c.items, ['a', 'b']);
    });

    test('retryMore mở lại đúng trang vừa hỏng', () async {
      var fail = true;
      final asked = <int>[];
      final c = _controller((page) async {
        asked.add(page);
        if (page == 1) return ['a', 'b'];
        if (fail) throw StateError('mạng hỏng');
        return ['c', 'd'];
      });

      await c.loadMore();
      await c.loadMore();
      fail = false;
      await c.retryMore();

      expect(asked, [1, 2, 2], reason: 'thử lại đúng trang 2, không nhảy cóc');
      expect(c.items, ['a', 'b', 'c', 'd']);
      expect(c.error, isNull);
    });

    test('retryMore khi không có lỗi thì không làm gì', () async {
      final src = _Pages({
        1: ['a', 'b'],
      });
      final c = _controller(src.load);
      await c.retryMore();
      expect(src.asked, isEmpty);
    });
  });

  test('lượt cũ về sau không ghi đè lượt mới', () async {
    // Đổi bộ lọc hai lần thật nhanh: request đầu chậm, về sau request thứ hai.
    final gate = Completer<void>();
    var calls = 0;
    final c = _controller((page) async {
      if (++calls == 1) {
        await gate.future;
        return ['cũ'];
      }
      return ['mới'];
    });

    final slow = c.loadMore();
    c.reset(); // người dùng đổi bộ lọc -> bump thế hệ
    await c.loadMore();
    expect(c.items, ['mới']);

    gate.complete();
    await slow;
    expect(c.items, ['mới'], reason: 'kết quả cũ phải bị bỏ, không chen vào');
  });

  test('reset xoá sạch cả bộ nhớ dedup', () async {
    final src = _Pages({
      1: ['a', 'b'],
    });
    final c = _controller(src.load);

    await c.loadMore();
    c.reset();
    expect(c.items, isEmpty);
    expect(c.error, isNull);

    // 'a' từng thấy ở lượt trước — sau reset nó phải được nhận lại, nếu không
    // đổi bộ lọc rồi quay về sẽ ra lưới thủng lỗ chỗ.
    await c.loadMore();
    expect(c.items, ['a', 'b']);
  });

  test(
    'primeFromCache coi như đã có trang 1, cuộn tiếp là tải trang 2',
    () async {
      final src = _Pages({
        2: ['c', 'd'],
      });
      final c = _controller(src.load);

      c.primeFromCache(['a', 'b']);
      expect(c.items, ['a', 'b']);
      expect(c.page, 2);

      await c.loadMore();
      expect(src.asked, [2]);
      expect(c.items, ['a', 'b', 'c', 'd']);
    },
  );

  test('replaceFirstPage thay tại chỗ, không nháy về rỗng', () async {
    final c = _controller((page) async => ['x', 'y']);
    c.primeFromCache(['a', 'b']);

    var sawEmpty = false;
    c.addListener(() {
      if (c.items.isEmpty) sawEmpty = true;
    });

    await c.replaceFirstPage();
    expect(c.items, ['x', 'y']);
    expect(
      sawEmpty,
      isFalse,
      reason: 'clear trước khi có dữ liệu mới = lưới nháy về khung xương',
    );
  });

  test('kéo làm mới ra lượt ngắn vẫn còn tải tiếp', () async {
    final c = _controller((page) async => ['x']);
    await c.replaceFirstPage();
    expect(c.hasMore, isTrue);
  });

  test('replaceFirstPage ném lại lỗi để màn tự quyết hiện gì', () async {
    final c = _controller((page) async => throw StateError('hỏng'));
    c.primeFromCache(['a', 'b']);

    await expectLater(c.replaceFirstPage(), throwsStateError);
    expect(c.items, [
      'a',
      'b',
    ], reason: 'refresh hỏng không được xoá màn đang xem');
  });

  test('notify sau khi dispose không ném assertion', () async {
    final gate = Completer<List<String>>();
    final c = PaginatedListController<String>(loadPage: (page) => gate.future);

    final pending = c.loadMore();
    c.dispose();
    gate.complete(['a']);
    await pending; // request bay về sau khi màn đã đóng
    expect(c.disposed, isTrue);
  });
}
