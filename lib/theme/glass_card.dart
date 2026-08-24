import 'package:flutter/material.dart';

import 'tokens.dart';

/// Ba vai trò của card — đừng trộn.
enum GlassCardStyle {
  /// Card chuẩn: nền sáng, hairline rim, lift mềm.
  card,

  /// Card tiêu điểm: accent wash + rim + heroShadow. **Mỗi màn hình một cái.**
  hero,

  /// Giếng lõm bên trong card khác — không wash, không shadow.
  inset,
}

/// Card nội dung chuẩn của app (port từ `me-truyen-chu`).
///
/// Độ sâu **luôn** đến từ *hairline rim + soft shadow*, không bao giờ từ viền
/// đậm. Có [onTap] thì tự có ripple + hover.
class GlassCard extends StatelessWidget {
  final Widget child;
  final GlassCardStyle style;
  final EdgeInsetsGeometry? padding;
  final VoidCallback? onTap;

  /// Cắt nội dung theo bo góc — bật khi card chứa ảnh chạm mép.
  final bool clip;

  const GlassCard({
    super.key,
    required this.child,
    this.style = GlassCardStyle.card,
    this.padding,
    this.onTap,
    this.clip = false,
  });

  @override
  Widget build(BuildContext context) {
    final card = context.card;
    final glass = context.glass;
    final palette = context.palette;

    final isInset = style == GlassCardStyle.inset;
    final radius = BorderRadius.circular(
      isInset ? AppCard.insetRadius : AppCard.radius,
    );

    Widget content = Padding(
      padding: padding ?? const EdgeInsets.all(AppSpace.loose),
      child: child,
    );
    if (onTap != null) {
      content = Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: radius,
          hoverColor: context.surface.hoverFill,
          child: content,
        ),
      );
    }
    if (clip) content = ClipRRect(borderRadius: radius, child: content);

    final base = isInset ? card.inset : card.base;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: style == GlassCardStyle.hero ? null : base,
        borderRadius: radius,
        border: Border.all(
          color: switch (style) {
            GlassCardStyle.hero => palette.accent.withValues(alpha: 0.35),
            GlassCardStyle.card => glass.hair,
            GlassCardStyle.inset => glass.hair,
          },
        ),
        boxShadow: switch (style) {
          GlassCardStyle.hero => card.heroShadow,
          GlassCardStyle.card => card.shadow,
          GlassCardStyle.inset => null,
        },
        gradient: style == GlassCardStyle.hero
            ? LinearGradient(
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
                colors: [
                  Color.alphaBlend(card.tint18, base),
                  Color.alphaBlend(card.tint10, base),
                  base,
                ],
              )
            : null,
      ),
      child: content,
    );
  }
}
