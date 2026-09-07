/// Cấu hình đường đi của Kitsu API — gom mọi magic string, không rải trong
/// backend/mapper.
///
/// Kitsu là index **metadata anime** (JSON:API), mở tự do không cần key nhưng
/// **rate-limit chặt** (429 khi quá tay) — nên mọi request phải gửi `User-Agent`
/// + `Accept: application/vnd.api+json` (header bắt buộc, thiếu là API trả 403).
///
/// Khác omdb/episodate/cinemeta ở chỗ đây là JSON:API: dữ liệu bọc trong
/// `data` (mảng cho danh sách/tìm, **object đơn** cho chi tiết theo id), và phân
/// trang theo `page[limit]` + `page[offset]` (không phải `page[number]`).
library;

/// Host API Kitsu.
const String kKitsuBaseUrl = 'https://kitsu.io/api/edge';

/// Resource anime — vừa là danh sách/tìm/chi tiết, đường con `/episodes` cho
/// danh sách tập metadata.
const String kKitsuAnimePath = 'anime';

/// Số phim mỗi trang. Kitsu trả 10-20 ổn định; 20 đủ cho feed/tìm mà không tốn
/// request (rate-limit).
const String kKitsuPageLimit = '20';

/// User-Agent gửi kèm mọi request — Kitsu bắt buộc có UA hợp lệ, thiếu là chặn.
const String kKitsuUserAgent = 'me-phim/1.0 (Flutter metadata integration)';

/// Header `Accept` phải là JSON:API (không phải `application/json` thường) —
/// thiếu đúng content-type là API trả 403.
const String kKitsuAccept = 'application/vnd.api+json';
