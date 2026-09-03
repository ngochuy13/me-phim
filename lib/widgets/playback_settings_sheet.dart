import 'package:flutter/material.dart';

/// Tốc độ phát có thể chọn — đủ cho chuyển cảnh nhanh với xem 1.5x/2x.
const List<double> kPlaybackRates = [0.5, 0.75, 1.0, 1.25, 1.5, 2.0];

/// Sheet cài phát: chọn tốc độ phát + tuỳ chọn tự phát tập sau. Nhận [rate] +
/// [onRateChanged] và [autoplayNext] + [onAutoplayChanged] để parent giữ state,
/// áp vào player (media_kit `setRate`) và lưu qua Prefs.
///
/// Nguồn mở rộng sau này (chất lượng, phụ đề…) thì thêm mục vào bottom sheet
/// này — tách riêng để player_page không phình thêm state.
class PlaybackSettingsSheet extends StatelessWidget {
  final double value;
  final ValueChanged<double> onChanged;
  final bool autoplayNext;
  final ValueChanged<bool> onAutoplayChanged;

  const PlaybackSettingsSheet({
    super.key,
    required this.value,
    required this.onChanged,
    required this.autoplayNext,
    required this.onAutoplayChanged,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Text(
                'Phát nhanh',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            // Đánh dấu lựa chọn hiện tại bằng màu primary (giống pill Grid).
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final rate in kPlaybackRates)
                  ChoiceChip(
                    label: Text('${formatRate(rate)}×'),
                    selected: rate == value,
                    onSelected: (_) => onChanged(rate),
                    visualDensity: VisualDensity.compact,
                  ),
              ],
            ),
            const SizedBox(height: 8),
            const Divider(height: 1),
            // Tự phát tập sau — mặc định tắt vì không muốn máy tự nhảy tập khi
            // đang xem cùng người khác; bật thì hết tập sẽ phát liền tập kế.
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Tự phát tập sau'),
              subtitle: const Text('Hết tập sẽ tự mở tập tiếp theo'),
              value: autoplayNext,
              onChanged: onAutoplayChanged,
            ),
          ],
        ),
      ),
    );
  }

  /// Bỏ số 0 vô nghĩa ở đuôi: 1.0 → "1", 1.5 → "1.5", 0.75 → "0.75".
  /// Dùng chung cho chip và nhãn tốc độ trên thanh player.
  static String formatRate(double r) {
    final s = r.toStringAsFixed(2);
    return s.replaceFirst(RegExp(r'\.?0+$'), '');
  }
}
