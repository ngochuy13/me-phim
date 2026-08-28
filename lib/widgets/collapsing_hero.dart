import 'package:flutter/material.dart';

/// Hero **thu gọn** khi cuộn.
///
/// Banner cố định phía trên lưới ăn đứt ~230px màn hình mãi mãi: trên điện
/// thoại đó là gần một phần ba khung nhìn, người muốn lướt phim phải cuộn qua
/// nó rồi nó vẫn ngồi đó. Header này co dần từ đủ cao về 0 kèm fade + nhích
/// nhẹ lên trên — cuộn xuống thì lưới chiếm trọn màn, cuộn lên thì banner hiện
/// lại y nguyên, không cắt phựt như block cố định.
class CollapsingHeroDelegate extends SliverPersistentHeaderDelegate {
  final Widget child;
  final double height;

  const CollapsingHeroDelegate({required this.child, required this.height});

  @override
  double get minExtent => 0;

  @override
  double get maxExtent => height;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    final progress = (shrinkOffset / height).clamp(0.0, 1.0);
    final fade = 1.0 - Curves.easeIn.transform(progress);
    return ClipRect(
      child: Opacity(
        opacity: fade,
        child: Transform.translate(
          offset: Offset(0, -progress * 24),
          // OverflowBox giữ con ở chiều cao đầy đủ khi header co lại:
          // SliverPersistentHeader rót maxHeight = maxExtent - shrinkOffset, để
          // Column bị bóp theo là overflow ngay. Rót constraint cố định cho con
          // layout ở kích thước tự nhiên, phần thừa đã có ClipRect cắt.
          child: OverflowBox(
            alignment: Alignment.bottomCenter,
            minHeight: height,
            maxHeight: height,
            child: child,
          ),
        ),
      ),
    );
  }

  @override
  bool shouldRebuild(CollapsingHeroDelegate oldDelegate) =>
      child != oldDelegate.child || height != oldDelegate.height;
}
