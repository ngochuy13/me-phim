import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';

import 'pages/app_shell.dart';
import 'services/aggregate/source_api_pool.dart';
import 'services/movie_api.dart';
import 'services/prefs.dart';
import 'services/sync/sync_service.dart';
import 'theme/app_theme.dart';
import 'utils/route_observer.dart';

/// Điểm vào app. Nạp [Prefs] (nguồn đang chọn, bộ lọc, tiến độ xem) trước rồi
/// dựng [MovieApi] và đổ vào [AppShell]. Khi đổi nguồn từ AppShell, chuyển tiếp
/// qua `MovieApi.onSourceChanged` để HomePage nạp danh sách theo nguồn mới.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // media_kit cần khởi tạo 1 lần trước khi dùng player (libmpv native).
  MediaKit.ensureInitialized();
  final prefs = await Prefs.load();
  final api = MovieApi(source: prefs.source);
  // Kho facade theo nguồn: trang chủ và tìm kiếm gom phim từ **mọi** nguồn
  // đang bật, không chỉ nguồn đang chọn.
  final pool = SourceApiPool(primary: api);
  SyncService.instance.configure(prefs: prefs);
  runApp(MePhimApp(prefs: prefs, api: api, pool: pool));
}

class MePhimApp extends StatefulWidget {
  final Prefs prefs;
  final MovieApi api;
  final SourceApiPool pool;
  const MePhimApp({
    super.key,
    required this.prefs,
    required this.api,
    required this.pool,
  });

  @override
  State<MePhimApp> createState() => _MePhimAppState();
}

class _MePhimAppState extends State<MePhimApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Một lượt lúc mở app: đây là lúc dễ lệch nhất (máy khác xem trong khi máy
    // này đang tắt). Chạy nền, hỏng thì thôi — bấm "Đồng bộ ngay" trong tab
    // "Đang xem" sẽ báo lỗi tử tế.
    _pull();
  }

  /// App quay lại foreground -> kéo về xem máy khác đã xem tới đâu.
  ///
  /// Đây là nửa còn thiếu của đồng bộ: nửa "đẩy" đã có hẹn giờ sau mỗi lần ghi
  /// tiến độ, nhưng lúc đó máy này đang là máy đang xem. Cái người dùng thực sự
  /// thấy là mở app lên và phim đã ở đúng tập/phút vừa xem dở trên máy kia.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _pull();
  }

  void _pull() {
    if (!SyncService.instance.enabled) return;
    SyncService.instance.syncNow().catchError((_) => SyncResult.nothing);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Mê Phim',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      navigatorObservers: [appRouteObserver],
      home: AppShell(api: widget.api, pool: widget.pool, prefs: widget.prefs),
    );
  }
}
