import 'package:flutter/material.dart';

/// Token thiết kế — port nguyên bộ từ app đọc truyện `me-truyen-chu` để hai
/// app chung một ngôn ngữ thị giác ("mang cùng DNA tới phim": bình tĩnh, phẳng,
/// gần như borderless, accent xanh).
///
/// Mọi bề mặt/độ nổi/kích thước control lấy ở đây — **không gõ lại hex hay số
/// magic trong widget**. Đổi một số ở file này là đổi cả app.
///
/// Cách dùng: `context.palette`, `context.surface`, `context.glass` (xem
/// extension cuối file) thay vì tự dựng `AppPalette(Theme.of(context)...)`.

/// Bảng màu nền tảng. Light = giấy trắng ấm + mực gần đen; Dark = than chì sâu
/// + mực trắng ngà.
class AppPalette {
  final Brightness brightness;
  const AppPalette(this.brightness);

  bool get isDark => brightness == Brightness.dark;
  Color _p(Color light, Color dark) => isDark ? dark : light;

  Color get windowBg => _p(const Color(0xFFFFFFFF), const Color(0xFF0A0A0A));
  Color get panelBg => _p(const Color(0xFFF9F9F8), const Color(0xFF141414));
  Color get cardBg => _p(const Color(0xFFF3F3F2), const Color(0xFF1E1E1E));
  Color get cardBgHover => _p(const Color(0xFFECECEA), const Color(0xFF252525));
  Color get divider => _p(const Color(0x14000000), const Color(0x1FFFFFFF));

  /// Fill của action chính — **chữ trắng nằm trên nó**, nên cố định cả 2 theme.
  Color get accent => const Color(0xFF2F5BEA);

  /// Accent làm *dấu* trên bề mặt (icon, chữ). Ở dark phải sáng hơn [accent] để
  /// đạt 3:1 (WCAG 1.4.11) — **đừng gộp hai token này**: sáng [accent] lên sẽ
  /// tụt chữ trắng của nút xuống dưới ngưỡng.
  Color get accentOnSurface =>
      _p(const Color(0xFF2F5BEA), const Color(0xFF6E8BFF));
  Color get accentMuted => _p(const Color(0xFF3550C8), const Color(0xFF4E6BF0));
  Color get accentWash => _p(const Color(0xFFE7ECFD), const Color(0xFF1B2540));

  Color get online => _p(const Color(0xFF15803D), const Color(0xFF3FB950));
  Color get warn => _p(const Color(0xFFB45309), const Color(0xFFFFB020));

  Color get textPrimary => _p(const Color(0xFF1A1A18), const Color(0xFFF5F5F5));
  Color get textSecondary =>
      _p(const Color(0xFF62615B), const Color(0xFFA8A8A2));
  Color get textFaint => _p(const Color(0xFF8E8D86), const Color(0xFF6E6E68));
}

/// Lớp chrome: fill hover/selected, giếng lõm, shadow nâng bề mặt.
class AppSurface {
  final Brightness brightness;
  const AppSurface(this.brightness);

  bool get _d => brightness == Brightness.dark;
  Color _p(Color light, Color dark) => _d ? dark : light;

  Color get selectedFill =>
      _p(const Color(0x0D000000), const Color(0x14FFFFFF));

  /// Nhạt hơn [selectedFill] — hover **không được** trông như selected.
  Color get hoverFill => _p(const Color(0x07000000), const Color(0x0DFFFFFF));

  Color get accentWash => _p(const Color(0x142F5BEA), const Color(0x242F5BEA));
  Color get accentWashHover =>
      _p(const Color(0x1F2F5BEA), const Color(0x332F5BEA));

  /// Giếng lõm trong panel (cột danh sách).
  Color get recess => _p(const Color(0x08000000), const Color(0x0FFFFFFF));

  /// Lift mềm cho bề mặt nổi — độ sâu đến từ hairline + shadow, không từ viền.
  List<BoxShadow> get shadow => _d
      ? const [
          BoxShadow(
            color: Color(0x66000000),
            blurRadius: 18,
            offset: Offset(0, 6),
          ),
          BoxShadow(
            color: Color(0x33000000),
            blurRadius: 4,
            offset: Offset(0, 1),
          ),
        ]
      : const [
          BoxShadow(
            color: Color(0x14000000),
            blurRadius: 16,
            offset: Offset(0, 5),
          ),
          BoxShadow(
            color: Color(0x0A000000),
            blurRadius: 3,
            offset: Offset(0, 1),
          ),
        ];
}

/// Chrome mờ: pill, menu, thanh công cụ.
class AppGlass {
  final Brightness brightness;
  const AppGlass(this.brightness);

  bool get _d => brightness == Brightness.dark;
  Color _p(Color light, Color dark) => _d ? dark : light;

  Color get surfaceFill => _p(const Color(0xFFFFFFFF), const Color(0xFF202020));
  Color get surfaceHoverFill =>
      _p(const Color(0xFFF7F7F6), const Color(0xFF272727));

  /// Rim hairline quanh bề mặt kính.
  Color get hair => _p(const Color(0x14000000), const Color(0x1FFFFFFF));

  /// Rim rõ hơn cho bề mặt cần nổi hẳn.
  Color get lift => _p(const Color(0x2E000000), const Color(0x2EFFFFFF));

  List<BoxShadow> get cardShadow => _d
      ? const [
          BoxShadow(
            color: Color(0x59000000),
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ]
      : const [
          BoxShadow(
            color: Color(0x1A000000),
            blurRadius: 10,
            offset: Offset(0, 3),
          ),
        ];
}

/// Bề mặt card nội dung.
class AppCard {
  final Brightness brightness;
  const AppCard(this.brightness);

  bool get _d => brightness == Brightness.dark;
  Color _p(Color light, Color dark) => _d ? dark : light;

  static const double radius = 12;
  static const double insetRadius = 8;

  Color get base => _p(const Color(0xFFFFFFFF), const Color(0xFF1E1E1E));

  /// Tile lõm bên trong một card.
  Color get inset => _p(const Color(0xFFF7F7F5), const Color(0xFF181818));

  Color get tint10 => const Color(0x1A2F5BEA);
  Color get tint18 => const Color(0x2E2F5BEA);

  List<BoxShadow> get shadow => _d
      ? const [
          BoxShadow(
            color: Color(0x4D000000),
            blurRadius: 14,
            offset: Offset(0, 4),
          ),
        ]
      : const [
          BoxShadow(
            color: Color(0x12000000),
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ];

  List<BoxShadow> get heroShadow => _d
      ? const [
          BoxShadow(
            color: Color(0x66000000),
            blurRadius: 24,
            offset: Offset(0, 10),
          ),
          BoxShadow(
            color: Color(0x332F5BEA),
            blurRadius: 28,
            offset: Offset(0, 6),
          ),
        ]
      : const [
          BoxShadow(
            color: Color(0x1F000000),
            blurRadius: 22,
            offset: Offset(0, 9),
          ),
          BoxShadow(
            color: Color(0x1F2F5BEA),
            blurRadius: 26,
            offset: Offset(0, 6),
          ),
        ];
}

/// Một bộ số cho mọi control — đổi ở đây, không đổi ở call site.
class AppControl {
  AppControl._();

  /// Chiều cao control chuẩn của guide (macOS).
  static const double height = 32;

  /// Pill/chip trên thanh lọc. **Cả thanh phải cùng số này** để đọc như một dải.
  static const double pillHeight = 34;

  /// Ô nhập: cao hơn nút vì để *gõ*, không phải để *bấm*.
  static const double fieldHeight = 36;

  /// Nút chính giữ 44 cho vừa ngón tay (Apple HIG tối thiểu 44) — app này
  /// build cả mobile lẫn desktop.
  static const double primaryButtonHeight = 44;

  /// Cỡ tối thiểu cho nút **nằm trong một hàng** (`Row`). Theme cho nút
  /// Filled/Outlined `minimumSize: Size.fromHeight(...)` = rộng vô hạn (nút chính
  /// trải hết bề ngang) — đặt vào `Row` là layout nổ: bản debug báo lỗi, bản
  /// release **trắng cả trang**. Nút trong hàng phải ghi đè bằng cỡ này.
  static const Size inlineButtonMinSize = Size(0, 40);

  static const double radius = 8;
  static const double pillRadius = 11;
  static const double menuRadius = 6;
  static const double cardRadius = AppCard.radius;

  static const double fontSize = 13;
  static const double pillFontSize = 13.5;
  static const FontWeight fontWeight = FontWeight.w600;

  static const double iconSize = 16;
  static const double iconSizeChip = 13;

  static const EdgeInsets padding = EdgeInsets.symmetric(horizontal: 14);
  static const EdgeInsets paddingSmall = EdgeInsets.symmetric(horizontal: 10);
}

/// Chuyển động: liền mạch chứ không trang trí.
class AppMotion {
  AppMotion._();

  static const Duration hover = Duration(milliseconds: 130);
  static const Duration swap = Duration(milliseconds: 160);

  /// Sheet, expand/collapse, `AnimatedSwitcher` đổi nội dung.
  static const Duration sheet = Duration(milliseconds: 220);

  /// Chuyển trang / reset danh sách.
  static const Duration page = Duration(milliseconds: 300);

  /// Ảnh/hero fade-in.
  static const Duration fade = Duration(milliseconds: 200);

  /// Nhấp nháy tuần hoàn (skeleton / shimmer) — ngoại lệ `Curves.linear`; cấm
  /// dùng cho UI chức năng.
  static const Duration pulse = Duration(milliseconds: 1100);

  static const Curve curve = Curves.easeOut;

  /// Vào cảnh: decelerate (đi vào nhanh, chậm lại lúc dừng) — chuẩn cho
  /// sheet/detail/page mở ra.
  static const Curve enter = Curves.easeOutCubic;

  /// Ra cảnh: accelerate uyển chuyển cho UI bị thu hồi (đóng sheet, ẩn panel).
  static const Curve exit = Curves.easeIn;
}

/// Thang khoảng cách dùng lặp lại trong app.
class AppSpace {
  AppSpace._();

  static const double section = 24;
  static const double loose = 16;
  static const double normal = 8;
  static const double tight = 4;

  static const EdgeInsets rowPadding = EdgeInsets.symmetric(
    horizontal: 14,
    vertical: 11,
  );
}

/// Lối tắt đọc token từ `context` — khỏi lặp `AppPalette(Theme.of(...))`.
extension AppTokens on BuildContext {
  Brightness get _b => Theme.of(this).brightness;

  AppPalette get palette => AppPalette(_b);
  AppSurface get surface => AppSurface(_b);
  AppGlass get glass => AppGlass(_b);
  AppCard get card => AppCard(_b);
}
