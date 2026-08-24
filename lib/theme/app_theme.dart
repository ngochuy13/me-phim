import 'package:flutter/material.dart';

/// Tông màu toàn app.
///
/// Chủ đạo là màu "phim đêm" (xanh tím đậm) — lot phù hợp với app xem phim
/// trên nền tối, poster là điểm nhấn còn UI màu trung tính để phim nổi bật.
class AppColors {
  AppColors._();

  /// Seed cho `ColorScheme.fromSeed` — màu chính của app.
  static const seed = Color(0xFF6C5CE7);

  static const backgroundDark = Color(0xFF0B0E14);
}

/// Theme chung. Dùng `ColorScheme.fromSeed` để mọi component Material tự khớp
/// (chip, snackbar, tab…) thay vì tự style từng cái.
abstract class AppTheme {
  static ThemeData light() => _base(Brightness.light);
  static ThemeData dark() => _base(Brightness.dark);

  static ThemeData _base(Brightness brightness) {
    final scheme = ColorScheme.fromSeed(
      seedColor: AppColors.seed,
      brightness: brightness,
    );
    return ThemeData(
      colorScheme: scheme,
      scaffoldBackgroundColor: brightness == Brightness.dark
          ? AppColors.backgroundDark
          : scheme.surface,
      appBarTheme: AppBarTheme(
        centerTitle: false,
        elevation: 0,
        scrolledUnderElevation: 0.5,
        backgroundColor: Colors.transparent,
        foregroundColor: scheme.onSurface,
      ),
      // Ảnh poster vuông — card bo tròn nhẹ, bóng tối để ảnh nổi.
      cardTheme: CardThemeData(
        clipBehavior: Clip.antiAlias,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      navigationBarTheme: NavigationBarThemeData(
        elevation: 8,
        backgroundColor: brightness == Brightness.dark
            ? const Color(0xFF121722)
            : scheme.surface,
      ),
    );
  }
}
