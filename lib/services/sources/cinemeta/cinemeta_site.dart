/// Cấu hình đường đi của Cinemeta API — gom mọi magic string, không rải trong
/// backend/mapper.
///
/// Cinemeta là index metadata phim theo IMDb của Stremio (giống OMDb: tra cứu
/// thông tin, KHÔNG có link phát). Không cần key, mở tự do.
///
/// Khác omdb/episodate ở hai điểm quirk đã probe:
/// - **Path là `id/type/...json` dạng Stremio catalog/manifest**, tham số điên
///   theo kiểu `/type=...` ngay trong path (không phải query key=value).
/// - `/catalog/...` và `/meta/...` trả HTTP 307 **redirect sang tên miền phụ**
///   (`cinemeta-catalogs` / `cinemeta-live`). Client mặc định của Dart tự follow
///   redirect nên gọi trực tiếp `v3-cinemeta` là được — không cần tự nhảy mirror.
library;

/// Host API Cinemeta.
const String kCinemetaBaseUrl = 'https://v3-cinemeta.strem.io';

/// Feed "danh sách phim mới" = catalog xếp hạng `top` của Cinemeta. Không có
/// phân trang thật (bỏ qua `page`), không có lọc thể loại/loại như omdb/episodate
/// nên các cờ filter của nguồn để `false`.
const String kCinemetaCatalogPath = 'catalog';

/// Tìm kiếm theo từ khoá — path Stremio đánh dấu từ khoá bằng `search=<kw>`.
const String kCinemetaSearchMarker = 'search=';

/// Chi tiết phim — `meta/<type>/<id>.json`; `<type>` phải đúng (xem
/// `fetchMovieDetail` — series hỏi nhầm sẽ trả `{}`/phim sai).
const String kCinemetaMetaPath = 'meta';
