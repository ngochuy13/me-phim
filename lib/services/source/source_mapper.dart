import '../../models/category.dart';
import '../../models/episode.dart';
import '../../models/movie.dart';
import '../json.dart';

/// Dịch JSON **thô của một nguồn** sang model dùng chung của app.
///
/// Tách khỏi model là có chủ ý: model chỉ còn là dữ liệu thuần, không biết gì
/// về nguồn nào. Thêm nguồn mới = viết thêm một mapper, **không** đụng vào
/// `models/`.
abstract class SourceMapper {
  const SourceMapper();

  Movie movie(JsonMap json);
  Episode episode(JsonMap json);
  Category category(JsonMap json);

  /// Dịch một trang phim hoặc dải phim (danh sách / kết quả tìm / gợi ý).
  List<Movie> movies(dynamic data) => Json.list(data, movie);

  /// Dịch danh sách tập từ nhiều season (đã gom trước ở backend) —
  /// mapper con ghi đè nếu nguồn gom kiểu khác.
  List<Episode> episodes(dynamic data) => Json.list(data, episode);

  List<Category> categories(dynamic data) => Json.list(data, category);
}
