/// Cấu hình đường đi của Episodate API — gom mọi magic string, không rải trong
/// backend/mapper.
///
/// Episodate là API **metadata thuần** (tra thông tin phim bộ/TV), không cho
/// link phát. Không cần key, CORS mở nên gọi trực tiếp từ app được (đã probe).
///
/// Khác omdb (path rỗng, mọi thứ trong query): Episodate phân theo endpoint
/// theo đường dẫn — `most-popular`, `search`, `show-details` — và dùng query cho
/// tham số lẻ. Trong đó `show-details` nhận `q=<permalink>` **không có gạch
/// chéo đầu** (permalink từ search/most-popular là slug thuần, đã probe).
library;

/// Host API Episodate.
const String kEpisodateBaseUrl = 'https://www.episodate.com/api';

/// Endpoint "Xem nhiều" — feed thật sự của Episodate, không phải mẹo như omdb.
const String kEpisodateMostPopularPath = 'most-popular';

/// Endpoint tìm kiếm theo tên phim.
const String kEpisodateSearchPath = 'search';

/// Endpoint chi tiết phim.
const String kEpisodateDetailPath = 'show-details';
