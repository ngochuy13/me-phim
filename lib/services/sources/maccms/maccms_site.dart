/// Cấu hình một **resource site MacCMS** (苹果CMS) — engine chung của các kho
/// phim Trung Quốc, API `api.php/provide/vod` y hệt nhau giữa các site:
///
/// - `?ac=detail&t={type}&pg={n}` — một trang 20 phim **kèm luôn tập**
///   (`vod_play_url`), mới cập nhật trước.
/// - `?ac=detail&ids={id}` — chi tiết một phim.
/// - `?ac=detail&wd={từ khoá}` — tìm, nhưng **bỏ qua `t`**: kết quả lẫn phim của
///   mục khác nên backend phải tự lọc lại theo [typeId].
///
/// App chỉ lấy đúng một mục ([typeId]) của mỗi site — hiện là mục AI漫剧
/// (hoạt hình làm bằng AI). Đổi site = đổi [baseUrl] + [typeId], không viết lại
/// backend.
class MacCmsSite {
  /// Gốc API, kết thúc ở `/api.php/provide/vod`, không dấu `/` cuối.
  final String baseUrl;

  /// `type_id` của mục cần lấy — mỗi site đánh số riêng.
  final int typeId;

  /// Nhãn trong log.
  final String logName;

  const MacCmsSite({
    required this.baseUrl,
    required this.typeId,
    required this.logName,
  });

  /// MacCMS cố định 20 phim/trang, không nhận tham số cỡ trang.
  static const int pageSize = 20;

  Map<String, dynamic> listQuery(int page) => {
    'ac': 'detail',
    't': typeId,
    'pg': page,
  };

  Map<String, dynamic> searchQuery(String keyword, int page) => {
    'ac': 'detail',
    't': typeId,
    'wd': keyword,
    'pg': page,
  };

  Map<String, dynamic> detailQuery(String id) => {'ac': 'detail', 'ids': id};
}

/// Lượng Tử (lzi) — mục AI漫剧 ~16k bộ, nhiều tập mỗi bộ, CDN nhanh nhất.
const MacCmsSite kLziAiSite = MacCmsSite(
  baseUrl: 'https://cj.lziapi.com/api.php/provide/vod',
  typeId: 52,
  logName: 'LziAI',
);

/// Bạo Phong (bfzy) — mục AI漫剧 ~18k bộ, đa số gộp cả bộ vào một file.
const MacCmsSite kBfzyAiSite = MacCmsSite(
  baseUrl: 'https://bfzyapi.com/api.php/provide/vod',
  typeId: 68,
  logName: 'BfzyAI',
);
