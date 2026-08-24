import 'package:flutter/material.dart';

import '../services/movie_api.dart';
import '../services/prefs.dart';
import 'home_page.dart';
import 'source_page.dart';
import 'watching_page.dart';

/// Khung điều hướng chính: thanh dưới 3 tab, giữ trạng thái khi chuyển tab.
class AppShell extends StatefulWidget {
  final MovieApi api;
  final Prefs prefs;
  const AppShell({super.key, required this.api, required this.prefs});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _index = 0;

  /// Chỉ dựng tab đã mở -> tránh gọi API cho tab người dùng chưa xem.
  final Set<int> _built = {0};

  /// Bấm "Xem tiếp" / empty-state nhảy sang tab Phim mới.
  final ValueNotifier<int> _watchingRefresh = ValueNotifier(0);

  /// Đổi nguồn => cả tab Phim mới lẫn Đang xem nạp lại theo nguồn mới.
  final ValueNotifier<int> _sourceRefresh = ValueNotifier(0);

  @override
  void initState() {
    super.initState();
    // `onSourceChanged` là callback (không phải Listenable) — nối một lần ở đây.
    widget.api.onSourceChanged = _onSourceChanged;
  }

  void _onSourceChanged() {
    _sourceRefresh.value++;
    _watchingRefresh.value++;
  }

  void _select(int i) {
    // Bấm lại tab "Đang xem" -> revalidate ngầm để thấy phim vừa xem. Tính
    // TRƯỚC setState: `.value++` bắn notifyListeners đồng bộ, để trong updater
    // là chạy side effect giữa lúc dựng lại state (updater còn chạy hai lần
    // dưới StrictMode) — tách ra cho mạch rõ và không dội đôi.
    final revalidateWatching = i == 1 && _index != 1;
    setState(() {
      _built.add(i);
      _index = i;
    });
    if (revalidateWatching) {
      _watchingRefresh.value++;
    }
  }

  @override
  void dispose() {
    _watchingRefresh.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // IndexedStack giữ nguyên tab đã dựng nên chuyển qua lại không mất trạng
    // thái; tab chưa mở là ô rỗng (lazy).
    final content = IndexedStack(
      index: _index,
      children: [
        for (var i = 0; i < 3; i++)
          _built.contains(i) ? _pageAt(i) : const SizedBox.shrink(),
      ],
    );

    return Scaffold(
      body: content,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: _select,
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.movie_outlined),
            selectedIcon: Icon(Icons.movie_rounded),
            label: 'Phim mới',
          ),
          NavigationDestination(
            icon: Icon(Icons.play_circle_outline),
            selectedIcon: Icon(Icons.play_circle),
            label: 'Đang xem',
          ),
          NavigationDestination(
            icon: Icon(Icons.storage_outlined),
            selectedIcon: Icon(Icons.storage_rounded),
            label: 'Nguồn',
          ),
        ],
      ),
    );
  }

  Widget _pageAt(int i) => switch (i) {
    0 => HomePage(
      api: widget.api,
      prefs: widget.prefs,
      refreshTrigger: _sourceRefresh,
    ),
    1 => WatchingPage(
      api: widget.api,
      prefs: widget.prefs,
      refreshTrigger: _watchingRefresh,
      onEmptyAction: _gotoNew,
    ),
    _ => SourcePage(api: widget.api, prefs: widget.prefs),
  };

  /// Nút empty-state của "Đang xem" nhảy sang tab Phim mới.
  void _gotoNew() => _select(0);
}
