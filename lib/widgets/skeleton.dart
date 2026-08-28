import 'package:flutter/material.dart';

import '../theme/tokens.dart';

/// Bộ khung tải (skeleton/shimmer) thay cho vòng quay đặc cả màn hình lúc lần
/// đầu chưa có dữ liệu. Vẽ các khối nền phẳng theo tông [AppPalette.cardBg]
/// (cùng system "Grid"), nhấp nháy nhẹ bằng opacity để gợi "đang tải" mà không
/// cần thêm dependency shimmer. Giữ dáng y hệt nội dung thật để khi dữ liệu về
/// không bị nhảy layout.

/// Một khối xương: hình chữ nhật bo góc, màu nền card, opacity nhấp nháy.
class SkeletonBox extends StatefulWidget {
  final double width;
  final double height;
  final BorderRadius? borderRadius;

  const SkeletonBox({
    super.key,
    this.width = double.infinity,
    this.height = 14,
    this.borderRadius,
  });

  @override
  State<SkeletonBox> createState() => _SkeletonBoxState();
}

class _SkeletonBoxState extends State<SkeletonBox>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
    lowerBound: 0.35,
    upperBound: 0.75,
  )..repeat(reverse: true);

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final base = context.palette.cardBg;
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, child) => Opacity(opacity: _ctrl.value, child: child),
      child: Container(
        width: widget.width,
        height: widget.height,
        decoration: BoxDecoration(
          color: base,
          borderRadius:
              widget.borderRadius ?? BorderRadius.circular(AppControl.radius),
        ),
      ),
    );
  }
}

/// Khung tải cho phần phi thông tin phim (poster + dòng meta) trên chi tiết.
class DetailHeroSkeleton extends StatelessWidget {
  const DetailHeroSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: const [
          SkeletonBox(
            width: 130,
            height: 180,
            borderRadius: BorderRadius.all(Radius.circular(12)),
          ),
          SizedBox(width: 18),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SkeletonBox(width: double.infinity, height: 22),
                SizedBox(height: 10),
                SkeletonBox(width: 190, height: 14),
                SizedBox(height: 12),
                SkeletonBox(width: 110, height: 24),
                SizedBox(height: 22),
                SkeletonBox(width: double.infinity, height: 14),
                SizedBox(height: 8),
                SkeletonBox(width: double.infinity, height: 14),
                SizedBox(height: 8),
                SkeletonBox(width: 140, height: 14),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Khung tải cho một dòng tập trong danh sách.
class EpisodeRowSkeleton extends StatelessWidget {
  const EpisodeRowSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          SkeletonBox(
            width: 34,
            height: 34,
            borderRadius: const BorderRadius.all(Radius.circular(10)),
          ),
          const SizedBox(width: 12),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SkeletonBox(width: 160, height: 14),
                SizedBox(height: 7),
                SkeletonBox(width: 90, height: 11),
              ],
            ),
          ),
          const SizedBox(width: 12),
          SkeletonBox(
            width: 18,
            height: 18,
            borderRadius: const BorderRadius.all(Radius.circular(4)),
          ),
        ],
      ),
    );
  }
}

/// Khung một ô poster trong lưới — **khớp đúng dáng** [MoviePosterCard]: ảnh
/// 2:3 rồi hai dòng chữ bên dưới.
///
/// Placeholder cũ chỉ là một ô chữ nhật đặc kín cả ô, nên lúc dữ liệu về hai
/// dòng tên/năm mọc ra và cả lưới nhảy một nhịp. Chừa sẵn chỗ cho chữ thì
/// không nhảy.
class MoviePosterCardSkeleton extends StatelessWidget {
  const MoviePosterCardSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return const Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Chiếm hết phần cao còn lại: ô lưới đã cố định tỉ lệ, thêm
        // AspectRatio nữa thì khối xương hẹp hơn poster thật.
        Expanded(
          child: SkeletonBox(
            height: double.infinity,
            borderRadius: BorderRadius.all(Radius.circular(AppCard.radius)),
          ),
        ),
        SizedBox(height: 6),
        SkeletonBox(height: 13),
        SizedBox(height: 5),
        SkeletonBox(width: 76, height: 10),
      ],
    );
  }
}

/// Khung một hàng phim trong danh sách dọc (Đang xem, kết quả tìm dạng hàng).
class MovieRowSkeleton extends StatelessWidget {
  const MovieRowSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpace.normal,
        vertical: 6,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: const [
          SkeletonBox(
            width: 66,
            height: 99,
            borderRadius: BorderRadius.all(Radius.circular(8)),
          ),
          SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SkeletonBox(height: 15),
                SizedBox(height: 7),
                SkeletonBox(width: 140, height: 11),
                SizedBox(height: 14),
                SkeletonBox(height: 3),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
