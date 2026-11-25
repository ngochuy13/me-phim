import 'package:flutter/material.dart';

import '../services/movie_api.dart';
import 'pill_choice.dart';

/// Pill "Nguồn" đầu thanh lọc trang chủ: "Tất cả nguồn" hoặc chỉ một nguồn —
/// cùng mô hình với menu Nguồn của me-truyen-chu.
class SourceMenuPill extends StatelessWidget {
  /// Các nguồn chọn được (đang bật, phát được).
  final List<MovieSource> choices;

  /// Nguồn đang lọc riêng; `null` = tất cả.
  final MovieSource? only;

  /// `null` = về "Tất cả nguồn".
  final ValueChanged<MovieSource?> onSelected;

  const SourceMenuPill({
    super.key,
    required this.choices,
    required this.only,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) => PillChoice(
    label: only?.label ?? 'Tất cả nguồn',
    selected: only != null,
    icon: Icons.storage_rounded,
    showChevron: true,
    onTap: () => _pick(context),
  );

  /// Sheet trả **id** chứ không trả nguồn: đóng sheet cũng ra `null`, nên
  /// "Tất cả" phải là chuỗi rỗng để phân biệt với bấm ra ngoài.
  Future<void> _pick(BuildContext context) async {
    final id = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheet) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.6,
          ),
          child: ListView(
            shrinkWrap: true,
            children: [
              ListTile(
                leading: const Icon(Icons.layers_outlined),
                title: const Text('Tất cả nguồn'),
                subtitle: const Text('Gom phim Vietsub từ mọi nguồn đang bật'),
                selected: only == null,
                onTap: () => Navigator.of(sheet).pop(''),
              ),
              for (final s in choices)
                ListTile(
                  leading: const Icon(Icons.storage_outlined),
                  title: Text(s.label),
                  subtitle: Text(s.description),
                  selected: s == only,
                  onTap: () => Navigator.of(sheet).pop(s.id),
                ),
            ],
          ),
        ),
      ),
    );
    if (id == null || id == (only?.id ?? '')) return;
    onSelected(choices.where((s) => s.id == id).firstOrNull);
  }
}
