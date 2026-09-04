/// Một tập phim trong danh sách tập của một bộ.
///
/// Cân nhắc khi tách dữ liệu tập khỏi link phát:
/// - Danh sách tập (từ `seasons?mId`) chỉ có metadata + id nguồn, **chưa có**
///   link m3u8 — link phải hỏi qua `resolveStream` (mamphim bóc từ trang player
///   embed). Vì vậy [streamUrl] thường rỗng ở mức danh sách.
/// - [movieId] (khoá phim của nguồn) mang sẵn để `resolveStream` gọi đúng
///   endpoint phát mà không cần biết phim nào.
class Episode {
  /// Id gốc của tập trên nguồn (khoá `_id` của mùa). Giú phân biệt tập.
  final String id;

  /// Khoá phim của nguồn — cần để hỏi link phát (mamphim: `movie_id`).
  final String movieId;

  /// Số mùa (phim bộ nhiều mùa). 1 cho phim lẻ / phim bộ 1 mùa.
  final int season;
  final int index;
  final String name;
  final String serverName;

  /// Link phát trực tiếp (m3u8) nếu đã resolve được.
  final String? streamUrl;

  const Episode({
    required this.movieId,
    required this.season,
    required this.index,
    required this.name,
    this.id = '',
    this.serverName = '',
    this.streamUrl,
  });

  /// Sao chép với [streamUrl] mới — `resolveStream` trả bản này về cho player.
  Episode withStream(String? url) => Episode(
    id: id,
    movieId: movieId,
    season: season,
    index: index,
    name: name,
    serverName: serverName,
    streamUrl: url,
  );

  /// Gắn tên server (nhóm phát) — OPhim bọc `server_data` trong khối có
  /// `server_name`, `fetchEpisodes` gọi để tập hiện đúng server chọn.
  Episode copyWithServer(String serverName) => Episode(
    id: id,
    movieId: movieId,
    season: season,
    index: index,
    name: name,
    serverName: serverName,
    streamUrl: streamUrl,
  );

  /// Gắn khoá phim (payload tập không có) và mùa (nếu mapper chưa biết) —
  /// `fetchEpisodes` gọi để tập mang đủ dữ liệu cho `resolveStream`.
  Episode withMovieId(String mid, {int season = 0}) => Episode(
    id: id,
    movieId: movieId.isEmpty ? mid : movieId,
    season: this.season > 0 ? this.season : season,
    index: index,
    name: name,
    serverName: serverName,
    streamUrl: streamUrl,
  );

  /// Nhãn hiển thị trong danh sách tập: "Tập 5" (phim bộ) hay "Tập 5 · Mùa 3".
  String get label {
    if (season <= 1) return 'Tập $index';
    return 'Mùa $season · Tập $index';
  }
}
