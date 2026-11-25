import 'package:flutter/material.dart';

import '../services/aggregate/source_api_pool.dart';
import '../services/movie_api.dart';
import '../services/prefs.dart';
import '../theme/app_theme.dart';
import '../utils/responsive.dart';
import 'ai_animation_page.dart';
import 'home_page.dart';
import 'settings_page.dart';
import 'source_page.dart';
import 'watching_page.dart';

/// Khung điều hướng chính — port bố cục từ `me-truyen-chu`:
/// **desktop/tablet ngang dùng thanh bên trái (NavigationRail)**, điện thoại
/// dùng thanh dưới. Giữ trạng thái khi chuyển tab qua `IndexedStack` (lazy build).
class AppShell extends StatefulWidget {
  final MovieApi api;

  /// Kho facade theo nguồn — các màn gom đa nguồn (Trang chủ, Tìm kiếm) đọc
  /// nguồn khác nguồn đang chọn qua đây.
  final SourceApiPool pool;
  final Prefs prefs;
  const AppShell({
    super.key,
    required this.api,
    required this.pool,
    required this.prefs,
  });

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

  /// Vị trí tab "Đang xem" — chỗ treo chấm đỏ báo có tập mới.
  static const int _watchingTab = 2;

  @override
  void initState() {
    super.initState();
    // `onSourceChanged` là callback (không phải Listenable) — nối một lần ở đây.
    widget.api.onSourceChanged = _onSourceChanged;
    // Kho "Đang xem" bị ghi từ nhiều phía (xem phim, trộn sao lưu, lượt soát
    // tập mới) — nghe thẳng kho thay vì đoán lúc nào cần vẽ lại chấm đỏ.
    widget.prefs.localWatching.addListener(_onWatchingChanged);
  }

  void _onWatchingChanged() {
    if (mounted) setState(() {});
  }

  /// Bọc icon tab "Đang xem" bằng chấm đỏ đếm số phim vừa ra tập mới. Các tab
  /// khác trả về icon trần.
  Widget _icon(int i, IconData icon) {
    final count = i == _watchingTab ? widget.prefs.localWatching.freshCount : 0;
    if (count <= 0) return Icon(icon);
    return Badge.count(count: count, child: Icon(icon));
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
    final revalidateWatching = i == _watchingTab && _index != _watchingTab;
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
    widget.prefs.localWatching.removeListener(_onWatchingChanged);
    _watchingRefresh.dispose();
    _sourceRefresh.dispose();
    super.dispose();
  }

  static const _destinations = [
    (
      icon: Icons.movie_outlined,
      active: Icons.movie_rounded,
      label: 'Phim mới',
    ),
    (
      icon: Icons.auto_awesome_outlined,
      active: Icons.auto_awesome,
      label: 'Hoạt hình AI',
    ),
    (
      icon: Icons.play_circle_outline,
      active: Icons.play_circle,
      label: 'Đang xem',
    ),
    (
      icon: Icons.storage_outlined,
      active: Icons.storage_rounded,
      label: 'Nguồn',
    ),
    (
      icon: Icons.settings_outlined,
      active: Icons.settings_rounded,
      label: 'Cài đặt',
    ),
  ];

  // IndexedStack giữ nguyên tab đã dựng nên chuyển qua lại không mất trạng
  // thái; tab chưa mở là ô rỗng (lazy) để không gọi API trước khi cần.
  Widget get _content => IndexedStack(
    index: _index,
    children: [
      for (var i = 0; i < _destinations.length; i++)
        _built.contains(i) ? _pageAt(i) : const SizedBox.shrink(),
    ],
  );

  @override
  Widget build(BuildContext context) {
    // Desktop / tablet ngang: thanh điều hướng bên trái (giống app đọc truyện).
    if (Breakpoints.isWide(context)) {
      final extended = MediaQuery.sizeOf(context).width >= Breakpoints.expanded;
      return Scaffold(
        body: Row(
          children: [
            NavigationRail(
              extended: extended,
              minExtendedWidth: 190,
              selectedIndex: _index,
              onDestinationSelected: _select,
              labelType: extended
                  ? NavigationRailLabelType.none
                  : NavigationRailLabelType.all,
              groupAlignment: -0.85,
              leading: _BrandLogo(extended: extended),
              destinations: [
                for (var i = 0; i < _destinations.length; i++)
                  NavigationRailDestination(
                    icon: _icon(i, _destinations[i].icon),
                    selectedIcon: _icon(i, _destinations[i].active),
                    label: Text(_destinations[i].label),
                  ),
              ],
            ),
            const VerticalDivider(width: 1),
            Expanded(child: _content),
          ],
        ),
      );
    }

    // Điện thoại: thanh điều hướng dưới cùng.
    return Scaffold(
      body: _content,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: _select,
        destinations: [
          for (var i = 0; i < _destinations.length; i++)
            NavigationDestination(
              icon: _icon(i, _destinations[i].icon),
              selectedIcon: _icon(i, _destinations[i].active),
              label: _destinations[i].label,
            ),
        ],
      ),
    );
  }

  Widget _pageAt(int i) => switch (i) {
    0 => HomePage(
      api: widget.api,
      pool: widget.pool,
      prefs: widget.prefs,
      refreshTrigger: _sourceRefresh,
    ),
    1 => AiAnimationPage(pool: widget.pool, prefs: widget.prefs),
    _watchingTab => WatchingPage(
      api: widget.api,
      pool: widget.pool,
      prefs: widget.prefs,
      refreshTrigger: _watchingRefresh,
      onEmptyAction: _gotoNew,
      onOpenSettings: _gotoSettings,
    ),
    3 => SourcePage(api: widget.api, prefs: widget.prefs),
    _ => SettingsPage(
      prefs: widget.prefs,
      // Nhập sao lưu / đồng bộ có thể trộn thêm phim -> "Đang xem" nạp lại.
      onChanged: () => _watchingRefresh.value++,
    ),
  };

  /// Nút empty-state của "Đang xem" nhảy sang tab Phim mới.
  void _gotoNew() => _select(0);

  /// Máy vừa cài lại rơi thẳng vào "Đang xem" trống — lối duy nhất lấy lại
  /// tiến độ là nhập sao lưu, giờ nằm trong tab Cài đặt.
  void _gotoSettings() => _select(_destinations.length - 1);
}

/// Logo thương hiệu — hộp bo góc accent xanh chứa icon phim, đặt đầu thanh bên.
class _BrandLogo extends StatelessWidget {
  final bool extended;
  const _BrandLogo({required this.extended});

  @override
  Widget build(BuildContext context) {
    final logo = Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        gradient: AppTheme.brandGradient,
        borderRadius: BorderRadius.circular(12),
      ),
      child: const Icon(Icons.movie_rounded, color: Colors.white, size: 22),
    );
    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: extended ? 16 : 8,
        vertical: 12,
      ),
      child: Row(
        children: [
          logo,
          if (extended) ...[
            const SizedBox(width: 10),
            Text('MePhim', style: Theme.of(context).textTheme.titleSmall),
          ],
        ],
      ),
    );
  }
}
