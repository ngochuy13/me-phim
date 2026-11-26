/// Một video YouTube đã đọc từ RSS — đơn vị thô trước khi gom thành bộ
/// ([YouTubeSeries]). Giữ đủ để dựng thẻ phim và lưu lại giữa các phiên.
class YouTubeVideo {
  const YouTubeVideo({
    required this.id,
    required this.title,
    required this.channelId,
    required this.channelName,
    this.description = '',
    this.published,
  });

  /// Id video (11 ký tự, chỉ `[A-Za-z0-9_-]`).
  final String id;

  /// Tên video đã bỏ đuôi tên kênh.
  final String title;
  final String channelId;
  final String channelName;
  final String description;
  final DateTime? published;

  /// Mô tả lưu lại bị cắt ngắn: video cũ chỉ cần để nhận ra bộ, còn mô tả đầy
  /// đủ đã có ở lượt RSS mới. Không cắt thì kho lưu phình theo mỗi kênh.
  static const int _storedDescription = 280;

  Map<String, dynamic> toJson() => {
    'i': id,
    't': title,
    'c': channelId,
    'n': channelName,
    if (description.isNotEmpty)
      'd': description.length > _storedDescription
          ? description.substring(0, _storedDescription)
          : description,
    if (published case final p?) 'p': p.millisecondsSinceEpoch,
  };

  /// `null` khi bản lưu hỏng / thiếu khoá — bỏ mục đó chứ không làm hỏng kho.
  static YouTubeVideo? fromJson(Map<String, dynamic> json) {
    final id = json['i'];
    final title = json['t'];
    final channelId = json['c'];
    if (id is! String || title is! String || channelId is! String) return null;
    final p = json['p'];
    return YouTubeVideo(
      id: id,
      title: title,
      channelId: channelId,
      channelName: json['n'] is String ? json['n'] as String : '',
      description: json['d'] is String ? json['d'] as String : '',
      published: p is int
          ? DateTime.fromMillisecondsSinceEpoch(p, isUtc: true)
          : null,
    );
  }
}
