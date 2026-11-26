import 'package:flutter/material.dart';

import '../models/episode.dart';
import '../models/movie.dart';
import '../theme/tokens.dart';

/// Tên bộ, phần đang phát, kênh — ngay dưới trình phát. Mô tả để riêng
/// ([YouTubeDescription]) xuống cuối: mô tả kênh dài, đặt trên thì đẩy danh
/// sách phần khỏi màn hình.
class YouTubeVideoInfo extends StatelessWidget {
  const YouTubeVideoInfo({super.key, required this.movie, required this.part});

  final Movie movie;
  final Episode part;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final outline = Theme.of(context).colorScheme.outline;
    final channel = movie.lang;
    return Padding(
      padding: const EdgeInsets.all(AppSpace.loose),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: AppSpace.normal,
        children: [
          Text(movie.title, style: text.titleMedium),
          Text(
            [
              if (movie.hasSeries) part.name,
              channel,
            ].where((s) => s.isNotEmpty).join(' · '),
            style: text.bodySmall?.copyWith(color: outline),
          ),
        ],
      ),
    );
  }
}

/// Mô tả video (của phần đầu) ở cuối màn phát.
class YouTubeDescription extends StatelessWidget {
  const YouTubeDescription(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    if (text.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.all(AppSpace.loose),
      child: Text(text, style: Theme.of(context).textTheme.bodyMedium),
    );
  }
}
