import '../models/episode.dart';
import '../models/movie.dart';
import 'movie_api.dart';
import 'sources/youtube/youtube_feed_parser.dart';

/// Phần (tập) của một bộ YouTube cho màn phát: danh sách phần và id video
/// của từng phần.
///
/// Màn phát mở từ trang chi tiết có sẵn danh sách tập; mở từ "Đang xem" thì
/// chỉ có (bộ, số thứ tự phần) nên phải hỏi lại nguồn.
class YouTubeParts {
  const YouTubeParts(this.api);

  final MovieApi api;

  /// [given] nếu có, không thì hỏi nguồn; lỗi thì chỉ còn [opening].
  Future<List<Episode>> load(
    Movie movie,
    Episode opening,
    List<Episode> given,
  ) async {
    if (given.isNotEmpty) return given;
    try {
      final parts = await api.fetchEpisodes(movie.id);
      return parts.isEmpty ? [opening] : parts;
    } on ApiException {
      return [opening];
    }
  }

  /// Bản đầy đủ (có id video) của [ep] trong [parts], hoặc chính [ep].
  static Episode match(List<Episode> parts, Episode ep) {
    for (final p in parts) {
      if (p.season == ep.season && p.index == ep.index) return p;
    }
    return ep;
  }

  /// Id video của [ep]: có sẵn trong [Episode.id], không thì để nguồn tra.
  Future<String> videoIdOf(Episode ep) async {
    if (ep.id.isNotEmpty) return ep.id;
    final resolved = await api.resolveStream(ep);
    final id = YouTubeFeedParser.videoIdOf(resolved.streamUrl);
    if (id.isEmpty) throw const ApiException('Không tìm thấy video của phần.');
    return id;
  }
}
