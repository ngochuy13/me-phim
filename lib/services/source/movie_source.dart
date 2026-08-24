import '../movie_backend.dart';
import 'source_capabilities.dart';

/// Mô tả một nguồn phim: nhãn hiển thị, khả năng, và cách dựng client.
///
/// Là **hằng số** nên UI đọc được nhãn/khả năng của mọi nguồn mà không phải
/// khởi tạo client nào. Thêm nguồn = khai một [MovieSource] cạnh client của nó
/// rồi thêm vào `SourceRegistry.all`.
class MovieSource {
  /// Khoá bền, dùng làm khoá lưu (nguồn đang chọn, tiến độ xem).
  /// **Không đổi** sau khi phát hành — đổi là người dùng mất tiến độ xem.
  final String id;

  /// Tên hiển thị trong bộ chọn nguồn.
  final String label;

  /// Host API — hiện dưới nhãn cho người dùng biết đang lấy dữ liệu ở đâu.
  final String host;

  /// Mô tả ngắn nội dung nguồn.
  final String description;

  final SourceCapabilities capabilities;

  /// Dựng client mới. Facade gọi mỗi lần đổi nguồn.
  final MovieBackend Function() build;

  const MovieSource({
    required this.id,
    required this.label,
    required this.host,
    required this.description,
    required this.build,
    this.capabilities = const SourceCapabilities(),
  });

  @override
  bool operator ==(Object other) => other is MovieSource && other.id == id;

  @override
  int get hashCode => id.hashCode;
}
