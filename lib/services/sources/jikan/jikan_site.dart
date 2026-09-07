/// Cấu hình đường đi + query của Jikan API — gom mọi magic string ở một chỗ.
///
/// Jikan là proxy **metadata anime của MyAnimeList (MAL)** — không cần key,
/// rate-limit ~3 req/s nhưng **thỉnh thoảng 504 nếu MAL đang nghẽn** (Jikan báo
/// "failed to connect to MyAnimeList" — lỗi phía upstream, không phải lỗi app).
/// Vì vậy backend phải bóc response 504 thành [ApiException] rõ ràng, không nuốt
/// thành list rỗng — UI báo nguồn đang lỗi thay vì hiện "không có phim".
///
/// Quirk JSON: đây là kiểu cổ điển `{pagination, data}` khác hẳn JSON:API của
/// Kitsu: `data[]` là mảng phim cho danh sách/tìm, **object đơn** cho chi tiết
/// theo id; `mal_id` là khoá số; `images` là **map lồng** `{jpg:{image_url,…}}`.
library;

/// Host API Jikan. Không có hậu `/` để `_uri` ghép base + path không trùng dấu.
const String kJikanBaseUrl = 'https://api.jikan.moe/v4';

/// Resource anime — vừa danh sách/tìm/chi tiết (đường con `/episodes` cho tập).
const String kJikanAnimePath = 'anime';

/// Feed khám phá "Phim mới" — top anime của MAL (không kèm lọc để tránh nhánh
/// 504 hay gặp; lọc type TỪ backend truyền tham số `type`).
const String kJikanTopPath = 'top/anime';

/// Số phim mỗi trang. Jikan `limit` tối đa 25; dùng 20 vừa đủ feed/tìm mà gọn.
const String kJikanPageLimit = '20';

/// User-Agent kèm mọi request — Jikan không bắt buộc chặt như Kitsu nhưng gửi
/// để giống một client hợp lệ, tranh bị spam-limit ngoài ý muốn.
const String kJikanUserAgent = 'me-phim/1.0 (Flutter metadata integration)';
