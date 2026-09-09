import 'package:flutter/material.dart';

import 'tokens.dart';

export 'tokens.dart';

/// Transition chuyển trang nhẹ: fade + slide rất nhỏ (4% chiều rộng, ~220ms,
/// ease-out) thay cho slide cứng mặc định. Gắn qua `pageTransitionsTheme` nên
/// áp cho mọi `MaterialPageRoute`, không cần sửa từng chỗ push.
class CalmPageTransitions extends PageTransitionsBuilder {
  const CalmPageTransitions();

  @override
  Widget buildTransitions<T>(
    Route<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    // Tôn trọng Reduce Motion (accessibility): rút gọn về fade rất ngắn thay
    // vì slide — vẫn giữ trạng thái/chức năng, chỉ bỏ phần chuyển động thừa.
    final reduce = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final curved = CurvedAnimation(parent: animation, curve: AppMotion.enter);
    if (reduce) {
      return FadeTransition(
        opacity: CurvedAnimation(parent: animation, curve: Curves.easeIn),
        child: child,
      );
    }
    final slide = Tween<Offset>(
      begin: const Offset(0.04, 0),
      end: Offset.zero,
    ).animate(curved);
    return SlideTransition(
      position: slide,
      child: FadeTransition(opacity: curved, child: child),
    );
  }
}

/// Hệ giao diện "Grid" — macOS desktop bình tĩnh, phẳng, gần như borderless.
///
/// Nguyên tắc: phân tách bằng **shadow mềm + hairline 1px** (không viền đậm),
/// bề mặt trắng/than chì rất nhạt, accent xanh `#2F5BEA`, bo góc thang macOS
/// (nút 8 · card 12 · menu 6), system font. Sáng & tối luôn song hành — mọi
/// màu resolve từ token trong [AppPalette], không hardcode ở call site.
/// (Port nguyên bộ từ `me-truyen-chu` để hai app đồng nhất.)
class AppTheme {
  AppTheme._();

  static const List<Color> brandColors = [
    Color(0xFF5C7CF0),
    Color(0xFF2F5BEA),
    Color(0xFF3550C8),
  ];

  static const LinearGradient brandGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: brandColors,
  );

  /// Đốm nền — để rất mờ, gần như không thấy (triết lý "calm, phẳng").
  static const List<Color> blobColors = [
    Color(0xFFDDE4F6),
    Color(0xFFE9E9E7),
    Color(0xFFE4E7F2),
  ];

  static final ThemeData _light = _build(Brightness.light);
  static final ThemeData _dark = _build(Brightness.dark);

  static ThemeData light() => _light;
  static ThemeData dark() => _dark;

  static ThemeData _build(Brightness brightness) {
    final p = AppPalette(brightness);
    final scheme =
        ColorScheme.fromSeed(
          seedColor: p.accent,
          brightness: brightness,
        ).copyWith(
          primary: p.accent,
          onPrimary: Colors.white,
          primaryContainer: p.accentWash,
          onPrimaryContainer: p.accentOnSurface,
          secondary: p.accentOnSurface,
          surface: p.windowBg,
          onSurface: p.textPrimary,
          surfaceContainerLowest: p.windowBg,
          surfaceContainerLow: p.cardBg,
          surfaceContainer: p.cardBg,
          surfaceContainerHigh: p.cardBgHover,
          surfaceContainerHighest: p.cardBgHover,
          onSurfaceVariant: p.textSecondary,
          outline: p.textFaint,
          outlineVariant: p.divider,
        );

    final base = ThemeData(
      colorScheme: scheme,
      useMaterial3: true,
      scaffoldBackgroundColor: scheme.surface,
    );

    final textTheme = _textTheme(base.textTheme, p);
    const shrink = MaterialTapTargetSize.shrinkWrap;

    return base.copyWith(
      textTheme: textTheme,
      scaffoldBackgroundColor: p.windowBg,
      appBarTheme: AppBarTheme(
        backgroundColor: p.windowBg,
        foregroundColor: p.textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: textTheme.titleLarge,
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: p.cardBg,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppCard.radius),
          side: BorderSide(color: p.divider),
        ),
        clipBehavior: Clip.antiAlias,
        margin: EdgeInsets.zero,
      ),
      // Chip chọn = fill accent, nên nhãn PHẢI đổi sang trắng — nhưng **đừng
      // gói cả TextStyle vào `WidgetStateTextStyle`**: `RawChip` không bao giờ
      // gọi `.resolve()` trên `labelStyle`, nó chỉ resolve đúng trường `color`.
      // Một `WidgetStateTextStyle` bị đọc như `TextStyle()` RỖNG (chính lời
      // Flutter ghi trong doc) nên mất sạch cỡ chữ, độ đậm lẫn màu, nhãn rơi về
      // màu mặc định nhạt hoét không đọc nổi. Cách chạy được: TextStyle tĩnh,
      // riêng màu là `WidgetStateColor`.
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppControl.pillRadius),
        ),
        side: BorderSide.none,
        backgroundColor: p.cardBg,
        selectedColor: p.accent,
        checkmarkColor: Colors.white,
        labelStyle: TextStyle(
          fontSize: AppControl.pillFontSize,
          fontWeight: AppControl.fontWeight,
          color: WidgetStateColor.resolveWith(
            (states) => states.contains(WidgetState.selected)
                ? Colors.white
                : p.textSecondary,
          ),
        ),
        padding: AppControl.paddingSmall.copyWith(top: 6, bottom: 6),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: p.cardBg,
        hintStyle: textTheme.bodyMedium?.copyWith(color: p.textFaint),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(color: p.divider),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(color: p.accent, width: 1.5),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(AppControl.primaryButtonHeight),
          tapTargetSize: shrink,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppControl.radius),
          ),
          textStyle: textTheme.labelLarge,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size.fromHeight(AppControl.primaryButtonHeight),
          tapTargetSize: shrink,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppControl.radius),
          ),
          side: BorderSide(color: p.divider),
          textStyle: textTheme.labelLarge,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          tapTargetSize: shrink,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppControl.radius),
          ),
          textStyle: textTheme.labelLarge,
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: p.windowBg,
        surfaceTintColor: Colors.transparent,
        elevation: 8,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppControl.menuRadius),
          side: BorderSide(color: p.divider),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: p.panelBg,
        surfaceTintColor: Colors.transparent,
        indicatorColor: p.accentWash,
        elevation: 0,
        labelTextStyle: WidgetStatePropertyAll(textTheme.labelSmall),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: p.panelBg,
        indicatorColor: p.accentWash,
        selectedIconTheme: IconThemeData(color: p.accentOnSurface),
        selectedLabelTextStyle: textTheme.labelMedium?.copyWith(
          color: p.accentOnSurface,
        ),
        unselectedLabelTextStyle: textTheme.labelMedium,
      ),
      dividerTheme: DividerThemeData(color: p.divider, space: 1, thickness: 1),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: CalmPageTransitions(),
          TargetPlatform.fuchsia: CalmPageTransitions(),
          TargetPlatform.iOS: CalmPageTransitions(),
          TargetPlatform.linux: CalmPageTransitions(),
          TargetPlatform.macOS: CalmPageTransitions(),
          TargetPlatform.windows: CalmPageTransitions(),
        },
      ),
    );
  }

  /// Thang chữ theo guide (system font, heading w600).
  static TextTheme _textTheme(TextTheme base, AppPalette p) {
    TextStyle h(double size) => TextStyle(
      fontSize: size,
      fontWeight: FontWeight.w600,
      color: p.textPrimary,
    );
    TextStyle b(double size, {Color? color}) => TextStyle(
      fontSize: size,
      fontWeight: FontWeight.w400,
      color: color ?? p.textPrimary,
    );
    return base
        .copyWith(
          headlineSmall: h(25),
          titleLarge: h(22),
          titleMedium: h(17),
          titleSmall: h(14.5),
          bodyLarge: b(16.5),
          bodyMedium: b(15),
          bodySmall: b(13.5, color: p.textSecondary),
          labelLarge: h(14.5),
          labelMedium: h(13),
          labelSmall: h(12),
        )
        .apply(bodyColor: p.textPrimary, displayColor: p.textPrimary);
  }
}
