import 'package:flutter/widgets.dart';

/// Ngưỡng bố cục theo bề rộng màn hình — port từ `me-truyen-chu`.
enum FormFactor { compact, medium, expanded }

class Breakpoints {
  Breakpoints._();
  static const double medium = 720;
  static const double expanded = 1080;

  /// Có dùng bố cục desktop (điều hướng bên trái, nhiều cột) hay không.
  static bool isWide(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= medium;

  /// Số cột lưới phim theo bề rộng nội dung.
  ///
  /// **Cap cứng ở 4** — poster phim dọc hơn bìa truyện, quá nhiều cột làm ô
  /// nhỏ xíu nhìn xấu (user yêu cầu "1 hàng ~4 item"). Desktop rộng vẫn giữ 4,
  /// chỉ thu hẹp khi cửa sổ nhỏ lại.
  /// Điện thoại luôn giữ **2 cột**: poster một cột trên màn dọc biến lưới phim
  /// thành danh sách chữ và bắt cuộn gấp đôi để xem cùng số phim.
  static int movieColumns(double width) {
    if (width >= 1200) return 4;
    if (width >= 820) return 3;
    return 2;
  }
}

/// Giới hạn bề rộng nội dung và canh giữa (dễ đọc trên màn rộng).
class ContentWidth extends StatelessWidget {
  final Widget child;
  final double maxWidth;
  const ContentWidth({super.key, required this.child, this.maxWidth = 1200});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: child,
      ),
    );
  }
}
