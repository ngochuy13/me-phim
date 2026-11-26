import '../sources/anilist/anilist_backend.dart' show kAnilistSource;
import '../sources/cinemeta/cinemeta_backend.dart' show kCinemetaSource;
import '../sources/episodate/episodate_backend.dart' show kEpisodateSource;
import '../sources/jikan/jikan_backend.dart' show kJikanSource;
import '../sources/kitsu/kitsu_backend.dart' show kKitsuSource;
import '../sources/maccms/maccms_backend.dart' show kBfzyAiSource, kLziAiSource;
import '../sources/mamphim/mamphim_backend.dart' show kMamphimSource;
import '../sources/omdb/omdb_backend.dart' show kOmdbSource;
import '../sources/ophim/ophim_backend.dart' show kOphimSource;
import '../sources/tvmaze/tvmaze_backend.dart' show kTvmazeSource;
import '../sources/youtube/youtube_backend.dart' show kYouTubeAiSource;
import 'movie_source.dart';

/// Danh bạ các nguồn phim app hỗ trợ.
///
/// **Thêm nguồn mới**: viết `xxx_backend.dart` + `xxx_mapper.dart`, khai một
/// `MovieSource` trong file backend, rồi thêm đúng một dòng vào [all]. UI, lưu
/// trữ và facade tự chạy theo.
class SourceRegistry {
  SourceRegistry._();

  static const List<MovieSource> all = [
    kMamphimSource,
    kJikanSource,
    kAnilistSource,
    kOphimSource,
    kOmdbSource,
    kEpisodateSource,
    kCinemetaSource,
    kKitsuSource,
    kTvmazeSource,
    ...aiAnimation,
  ];

  /// Nguồn **hoạt hình AI** — có tab riêng, không gom vào "Tất cả" của trang
  /// chủ / tìm kiếm chung: hai kho Trung hàng chục nghìn bộ cập nhật liên tục,
  /// trộn vào là đẩy hết phim Vietsub xuống dưới. Xem `Prefs.feedSources`.
  ///
  /// YouTube (thuyết minh/Vietsub) đứng đầu: là nguồn ưu tiên khi gộp trùng.
  static const List<MovieSource> aiAnimation = [
    kYouTubeAiSource,
    kLziAiSource,
    kBfzyAiSource,
  ];

  /// Nguồn dùng khi chưa có lựa chọn nào được lưu.
  static const MovieSource fallback = kMamphimSource;

  /// Tra nguồn theo [id] đã lưu. Id lạ (nguồn bị gỡ) -> [fallback].
  static MovieSource byId(String? id) {
    for (final s in all) {
      if (s.id == id) return s;
    }
    return fallback;
  }
}
