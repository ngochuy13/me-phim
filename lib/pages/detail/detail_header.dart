import 'dart:ui';

import 'package:flutter/material.dart';

import '../../models/movie.dart';
import '../../widgets/movie_cover.dart';

/// Nền header: poster phóng to + làm mờ + gradient, cùng poster nhỏ nổi lên.
class DetailHeaderBackground extends StatelessWidget {
  final Movie movie;
  const DetailHeaderBackground({super.key, required this.movie});

  @override
  Widget build(BuildContext context) {
    final url = movie.backdrop.isNotEmpty ? movie.backdrop : movie.poster;
    // Màn thấp (điện thoại nằm ngang) không đủ chỗ cho poster 110×152 + 3 dòng
    // chữ: thu poster lại thay vì để chữ bị cắt.
    final short = MediaQuery.sizeOf(context).height < 640;
    return Stack(
      fit: StackFit.expand,
      children: [
        if (url.isNotEmpty)
          // Ảnh nền làm mờ -> giải mã cỡ nhỏ là đủ (disk cache qua MovieCover).
          MovieCover(url: url, fit: BoxFit.cover, placeholderIconSize: 44),
        BackdropFilter(
          // Blur toàn vùng là nguồn drop-frame chính khi cuộn header pinned
          // (phải composite cả vùng). Hạ sigma từ mặc định để mượt trên máy yếu
          // mà mắt thường khó thấy khác biệt — blur nhẹ đủ vì sau là ảnh cùng
          // một sắc.
          filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
          child: Container(color: Colors.black.withValues(alpha: 0.35)),
        ),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0x26000000), Color(0xBF000000)],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 64, 16, 18),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              // Poster nổi lên trên nền — bo góc + bóng tách khỏi backdrop.
              _poster(context, short ? 84 : 110, short ? 116 : 152),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.end,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      movie.title,
                      maxLines: short ? 2 : 3,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: short ? 18 : 20,
                        fontWeight: FontWeight.w800,
                        height: 1.2,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      movie.originTitle.isNotEmpty
                          ? movie.originTitle
                          : movie.lang.isNotEmpty
                          ? movie.lang
                          : movie.quality,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 13,
                      ),
                    ),
                    if (movie.status.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      HeroStatusPill(status: movie.status),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _poster(BuildContext context, double w, double h) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        boxShadow: const [
          BoxShadow(
            color: Color(0x55000000),
            blurRadius: 14,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: RepaintBoundary(
        child: MovieCover(
          url: movie.poster,
          width: w,
          height: h,
          fit: BoxFit.cover,
          radius: 12,
          placeholderIconSize: 32,
        ),
      ),
    );
  }
}

/// Pill trạng thái ("Hoàn tất", "Đang chiếu") trên nền ảnh — nền trắng mờ nên
/// đọc được dù ảnh sáng hay tối.
class HeroStatusPill extends StatelessWidget {
  final String status;
  const HeroStatusPill({super.key, required this.status});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        status,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

/// Header dọc cho cột trái desktop.
class DetailLeftHero extends StatelessWidget {
  final Movie movie;
  const DetailLeftHero({super.key, required this.movie});

  @override
  Widget build(BuildContext context) {
    final url = movie.backdrop.isNotEmpty ? movie.backdrop : movie.poster;
    // Không đặt chiều cao cố định: Stack tự co theo cột nội dung -> không tràn.
    return Stack(
      children: [
        Positioned.fill(
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (url.isNotEmpty)
                MovieCover(
                  url: url,
                  fit: BoxFit.cover,
                  placeholderIconSize: 48,
                ),
              BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                child: Container(color: Colors.black.withValues(alpha: 0.4)),
              ),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0x1A000000), Color(0xB3000000)],
                  ),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 28, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              MovieCover(
                url: movie.poster,
                width: 140,
                height: 196,
                radius: 12,
                placeholderIconSize: 40,
              ),
              const SizedBox(height: 14),
              Text(
                movie.title,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                  height: 1.2,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                movie.originTitle.isNotEmpty ? movie.originTitle : movie.lang,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white70, fontSize: 13),
              ),
              if (movie.status.isNotEmpty) ...[
                const SizedBox(height: 10),
                HeroStatusPill(status: movie.status),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
