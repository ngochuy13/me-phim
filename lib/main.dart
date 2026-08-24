import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';

import 'pages/app_shell.dart';
import 'services/movie_api.dart';
import 'services/prefs.dart';
import 'theme/app_theme.dart';

/// Điểm vào app. Nạp [Prefs] (nguồn đang chọn, bộ lọc, tiến độ xem) trước rồi
/// dựng [MovieApi] và đổ vào [AppShell]. Khi đổi nguồn từ AppShell, chuyển tiếp
/// qua `MovieApi.onSourceChanged` để HomePage nạp danh sách theo nguồn mới.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // media_kit cần khởi tạo 1 lần trước khi dùng player (libmpv native).
  MediaKit.ensureInitialized();
  final prefs = await Prefs.load();
  final api = MovieApi(source: prefs.source);
  runApp(MePhimApp(prefs: prefs, api: api));
}

class MePhimApp extends StatelessWidget {
  final Prefs prefs;
  final MovieApi api;
  const MePhimApp({super.key, required this.prefs, required this.api});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'ME phim',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      home: AppShell(api: api, prefs: prefs),
    );
  }
}
