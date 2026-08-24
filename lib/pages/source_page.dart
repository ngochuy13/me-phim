import 'package:flutter/material.dart';

import '../services/movie_api.dart';
import '../services/prefs.dart';

/// Tab "Nguồn": chọn nguồn phim đang dùng. Viết generic theo danh sách đăng ký
/// — không hardcode số nguồn, thêm nguồn mới là tự xuất hiện trong danh sách.
class SourcePage extends StatefulWidget {
  final MovieApi api;
  final Prefs prefs;
  const SourcePage({super.key, required this.api, required this.prefs});

  @override
  State<SourcePage> createState() => _SourcePageState();
}

class _SourcePageState extends State<SourcePage> {
  @override
  Widget build(BuildContext context) {
    final sources = widget.api.sources;
    return Scaffold(
      appBar: AppBar(title: const Text('Nguồn phim')),
      body: RadioGroup<String>(
        groupValue: widget.api.source.id,
        onChanged: _select,
        child: ListView(
          padding: const EdgeInsets.symmetric(vertical: 8),
          children: [
            for (final s in sources)
              ListTile(
                leading: _healthBadge(s.id),
                title: Text(s.label),
                subtitle: Text(
                  s.description,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                // Radio đánh dấu nguồn đang chọn; bấm dòng để chọn.
                trailing: Radio<String>(value: s.id),
                onTap: () => _select(s.id),
              ),
          ],
        ),
      ),
    );
  }

  void _select(String? id) {
    if (id == null) return;
    final source = widget.api.sourceById(id);
    if (source == null) return;
    widget.api.switchSource(source);
    widget.prefs.saveSource(source);
  }

  /// Cờ sức khoẻ của nguồn — chỉ có nghĩa cho nguồn đang chọn.
  Widget _healthBadge(String id) {
    final isActive = id == widget.api.source.id;
    final healthy = isActive && widget.api.sourceHealthy.value;
    return Icon(
      healthy ? Icons.cloud_done : Icons.storage_outlined,
      color: healthy ? Colors.green : Colors.grey,
    );
  }
}
