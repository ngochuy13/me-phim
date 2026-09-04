/// Cấu hình đường đi của OMDb API — gom mọi magic string, không rải trong
/// backend/mapper.
///
/// OMDb là API **metadata thuần** (tra thông tin phim theo IMDb), không cho
/// link phát. Nó chỉ nhận query của riêng nó — không có khái niệm "path" như
/// ophim/mamphim nên backend vẫn gọi qua `SourceHttp.get('', query)` với path
/// rỗng, mọi tham số đổ hết vào query.
library;

/// Host API OMDb.
const String kOmdbBaseUrl = 'https://www.omdbapi.com';

/// Key dùng chung (free tier) khai ở đây thay vì rải trong code: giữ là hằng để
/// **ghi đè được** bằng `--dart-define=OMDB_API_KEY=...` khi cần một key riêng,
/// và tránh lặp magic string khắp backend/test. Không phải bí mật thật sự —
/// key share công khai này ai dùng cũng chung bể quota 1000 req/ngày.
const String kOmdbApiKey = String.fromEnvironment(
  'OMDB_API_KEY',
  defaultValue: 'trilogy',
);
