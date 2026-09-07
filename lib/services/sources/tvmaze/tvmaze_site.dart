/// Cấu hình đường đi của TVmaze API — gom mọi magic string, không rải trong
/// backend/mapper.
///
/// TVmaze là index **metadata phim bộ/TV** phổ quát (không có phim lẻ): mỗi
/// `show` có episodes/cast/schedule đầy đủ. Không cần key, CORS mở, free.
/// Pháp lý: CC BY-SA 4.0 — dùng tự do miễn ghi credit TVmaze.
///
/// Khác omdb/episodate (mọi thứ trong query): TVmaze phân chia theo **path** —
/// `/shows`, `/search/shows`, `/shows/{id}`, `/shows/{id}/episodes` — chỉ search
/// dùng query `q=`. Hai quirk đã probe:
/// - **Search bọc `[{score, show:{...}}]`** — show nằm lồng dưới `show`, không
///   phải phần tử chính.
/// - **Feed `/shows?page=` là phân trang chỉ số, bắt đầu từ 0** — hết trang trả
///   404 chứ không trả mảng rỗng.
library;

/// Host API TVmaze.
const String kTvmazeBaseUrl = 'https://api.tvmaze.com';

/// Feed "danh sách phim" = chỉ mục toàn bộ `shows`, phân trang bằng `?page=`.
/// Chỉ số bắt đầu 0 (trang đầu = page 0); hết trang trả 404 nên chỉ đi từ 0.
const String kTvmazeShowsPath = 'shows';

/// Tìm kiếm theo tên phim — trả `[{score, show}]`, show nằm lồng dưới `show`.
const String kTvmazeSearchPath = 'search/shows';

/// Chi tiết phim theo id số (`shows/{id}`).
const String kTvmazeDetailPath = 'shows';

/// Danh sách tập metadata của một phim bộ (`shows/{id}/episodes`) — mỗi item là
/// mùa/tập (season/number/name/airdate/summary/image). Không có link phát.
const String kTvmazeEpisodesPath = 'episodes';
