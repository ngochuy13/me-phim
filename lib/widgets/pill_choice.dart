import 'package:flutter/material.dart';

import '../theme/tokens.dart';

/// Pill chọn-một cho thanh lọc — port từ `me-truyen-chu` để ba app cùng một
/// ngôn ngữ điều khiển.
///
/// Chọn = fill `accent` + **chữ trắng** + shadow; không chọn = mặt kính +
/// `textSecondary`. **Đừng dùng `FilterChip` nữa**: chip Material tự lấy màu
/// `secondaryContainer` (tím lavender) và tự tính chiều cao theo nội dung, nên
/// một thanh lọc trộn nhãn dài ngắn sẽ so le — pill này khoá cứng
/// [AppControl.pillHeight] để cả hàng đọc như một dải.
class PillChoice extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback? onTap;

  /// Glyph nhỏ trước nhãn (icon của bộ lọc).
  final IconData? icon;

  /// Mũi tên xuống cho pill mở menu.
  final bool showChevron;

  const PillChoice({
    super.key,
    required this.label,
    required this.selected,
    this.onTap,
    this.icon,
    this.showChevron = false,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final glass = context.glass;
    final fg = selected ? Colors.white : palette.textSecondary;

    return Semantics(
      selected: selected,
      button: true,
      child: AnimatedContainer(
        duration: AppMotion.hover,
        curve: AppMotion.curve,
        height: AppControl.pillHeight,
        decoration: BoxDecoration(
          color: selected ? palette.accent : glass.surfaceFill,
          borderRadius: BorderRadius.circular(AppControl.pillRadius),
          border: Border.all(color: selected ? palette.accent : glass.hair),
          boxShadow: selected ? glass.cardShadow : null,
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(AppControl.pillRadius),
            child: Padding(
              padding: AppControl.padding,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (icon != null) ...[
                    Icon(icon, size: AppControl.iconSizeChip, color: fg),
                    const SizedBox(width: 6),
                  ],
                  Text(
                    label,
                    style: TextStyle(
                      color: fg,
                      fontSize: AppControl.pillFontSize,
                      fontWeight: AppControl.fontWeight,
                    ),
                  ),
                  if (showChevron) ...[
                    const SizedBox(width: 4),
                    Icon(
                      Icons.expand_more_rounded,
                      size: AppControl.iconSizeChip + 3,
                      color: fg,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Hàng pill cuộn ngang. Một hàng phải đọc như **một dải** — cùng chiều cao,
/// cùng khoảng cách.
class PillBar extends StatelessWidget {
  final List<Widget> children;
  final EdgeInsets padding;

  const PillBar({
    super.key,
    required this.children,
    this.padding = const EdgeInsets.symmetric(horizontal: AppSpace.loose),
  });

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: padding,
      child: Row(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            children[i],
            if (i != children.length - 1)
              const SizedBox(width: AppSpace.normal),
          ],
        ],
      ),
    );
  }
}

/// Chip một bộ lọc đang áp — **bấm để xoá đúng chiều đó**.
///
/// Trước đây dải này chỉ là nhãn chết: thấy "Phim bộ · Hàn Quốc · Năm 2023" mà
/// muốn bỏ mỗi năm thì phải xoá sạch rồi chọn lại từ đầu. Nền accent wash + chữ
/// accent + dấu ✕: nhìn là biết đây là thứ đang giới hạn danh sách và gỡ được.
class ActiveFilterChip extends StatelessWidget {
  final String label;
  final VoidCallback onClear;

  const ActiveFilterChip({
    super.key,
    required this.label,
    required this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final radius = BorderRadius.circular(AppControl.pillRadius);
    return Semantics(
      button: true,
      label: 'Bỏ lọc $label',
      excludeSemantics: true,
      child: Material(
        color: palette.accentWash,
        borderRadius: radius,
        child: InkWell(
          borderRadius: radius,
          onTap: onClear,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 5, 7, 5),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: AppControl.pillFontSize - 1,
                    fontWeight: FontWeight.w600,
                    color: palette.accentOnSurface,
                  ),
                ),
                const SizedBox(width: 4),
                Icon(
                  Icons.close_rounded,
                  size: 13,
                  color: palette.accentOnSurface,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
