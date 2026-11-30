import 'episode.dart';
import 'movie.dart';

/// Một mục trong danh sách "Đang xem": phim + tập + vị trí phát dở.
///
/// Model thuần dữ liệu — lưu **cục bộ** qua `WatchProgressStore` trong bản này
/// (chưa có tài khoản/sync server). Nguồn nào sau này có sync thì khoá theo
/// `SourceCapabilities` như bên đọc truyện.
class Watch {
  final Movie movie;

  /// Mùa + tập đang xem dở (để mở lại đúng tập).
  final int season;
  final int episodeIndex;

  /// Id tập, chỉ có với nguồn khoá tập theo id
  /// (`SourceCapabilities.episodeKeyById`). Rỗng = mở lại theo [episodeIndex].
  ///
  /// Cần vì số thứ tự có thể trôi: YouTube tìm thêm phần cũ là phần đó chèn lên
  /// đầu, "phần 2" hôm qua thành "phần 12" hôm nay.
  final String episodeId;

  /// Tên tập lúc xem ("Phần 5 · P10"), đi cùng [episodeId]. Rỗng = nhãn dựng từ
  /// số thứ tự.
  final String episodeName;

  /// Vị trí phát, ms. Nguồn sự thật cho thanh progress.
  final int positionMs;
  final int durationMs;
  final DateTime? updatedAt;

  /// Khoá `MovieSource.id` của nguồn mà phim thuộc về. Rỗng với mục chưa gắn —
  /// lớp tầng trên điền khi lưu.
  final String source;

  /// Số tập đã ra **lúc người dùng xem lần gần nhất** — cái mốc để biết sau đó
  /// nguồn ra thêm bao nhiêu tập.
  ///
  /// `0` nghĩa là chưa có mốc (mục cũ từ bản trước, hoặc chưa hỏi được nguồn
  /// lần nào). Không mốc thì không bao giờ báo "tập mới": báo bừa một lần là
  /// lần sau không ai tin cái huy hiệu nữa.
  final int seenEpisodes;

  /// Lần gần nhất đi hỏi nguồn xem phim ra thêm tập chưa — `null` là chưa hỏi.
  final DateTime? checkedAt;

  /// Phim đã bị giấu khỏi danh sách "Đang xem" hay chưa.
  ///
  /// Giấu chứ không xoá: vị trí phát dở vẫn còn nguyên, mở lại là xem tiếp
  /// đúng chỗ. Xoá hẳn thì máy kia còn giữ bản cũ, vòng đồng bộ sau nó dựng
  /// phim đó dậy — người dùng dọn mãi không sạch.
  final bool hidden;

  /// Lần cuối trạng thái [hidden] đổi (millis). Là dấu để trộn giữa các máy:
  /// bên ra tay sau thắng. Ghi cả lượt *hiện lại* chứ không chỉ lượt giấu.
  final int hiddenAt;

  const Watch({
    required this.movie,
    required this.season,
    required this.episodeIndex,
    this.episodeId = '',
    this.episodeName = '',
    this.positionMs = 0,
    this.durationMs = 0,
    this.updatedAt,
    this.source = '',
    this.seenEpisodes = 0,
    this.checkedAt,
    this.hidden = false,
    this.hiddenAt = 0,
  });

  /// Số tập vừa ra thêm kể từ lần xem gần nhất — `0` khi chưa có mốc.
  int get freshEpisodes {
    if (seenEpisodes <= 0) return 0;
    final now = movie.episodeCurrent;
    return now <= seenEpisodes ? 0 : now - seenEpisodes;
  }

  /// Số tập còn lại sau tập đang xem — `0` khi không biết.
  ///
  /// Lấy số lớn hơn giữa tổng dự kiến và số đã ra: lượt soát tập mới chỉ cập
  /// nhật số đã ra, nguồn nào tổng = số đã ra (YouTube) thì tổng đứng yên.
  int get remainingEpisodes {
    if (!movie.hasSeries || movie.episodeTotal <= 0 || episodeIndex <= 0) {
      return 0;
    }
    final total = movie.episodeTotal > movie.episodeCurrent
        ? movie.episodeTotal
        : movie.episodeCurrent;
    return (total - episodeIndex).clamp(0, total);
  }

  /// Tiến độ 0..1 cho thanh progress (chia 0-an toàn).
  double get progress =>
      durationMs > 0 ? (positionMs / durationMs).clamp(0.0, 1.0) : 0.0;

  /// Nhãn tập hiển thị trên thẻ "Đang xem".
  String get episodeLabel {
    if (episodeName.isNotEmpty) return episodeName;
    return season <= 1
        ? 'Tập $episodeIndex'
        : 'Mùa $season · Tập $episodeIndex';
  }

  /// Dựng [Episode] để mở player — tên là [episodeLabel] (tên tập nếu có, không
  /// thì mùa + số); player resolve link theo [episodeId] nếu có, không
  /// thì theo (movieId, season, index).
  Episode toEpisode({String movieId = ''}) => Episode(
    id: episodeId,
    movieId: movieId.isEmpty ? movie.id : movieId,
    season: season,
    index: episodeIndex,
    name: episodeLabel,
  );

  Watch copyWith({
    Movie? movie,
    int? positionMs,
    int? durationMs,
    DateTime? updatedAt,
    int? seenEpisodes,
    DateTime? checkedAt,
    bool? hidden,
    int? hiddenAt,
  }) => Watch(
    movie: movie ?? this.movie,
    season: season,
    episodeIndex: episodeIndex,
    episodeId: episodeId,
    episodeName: episodeName,
    positionMs: positionMs ?? this.positionMs,
    durationMs: durationMs ?? this.durationMs,
    updatedAt: updatedAt ?? this.updatedAt,
    source: source,
    seenEpisodes: seenEpisodes ?? this.seenEpisodes,
    checkedAt: checkedAt ?? this.checkedAt,
    hidden: hidden ?? this.hidden,
    hiddenAt: hiddenAt ?? this.hiddenAt,
  );

  Map<String, dynamic> toStore() => {
    'movie': movie.toStore(),
    'season': season,
    'episodeIndex': episodeIndex,
    if (episodeId.isNotEmpty) 'episodeId': episodeId,
    if (episodeName.isNotEmpty) 'episodeName': episodeName,
    'positionMs': positionMs,
    'durationMs': durationMs,
    'updatedAt': updatedAt?.toIso8601String(),
    'source': source,
    'seenEpisodes': seenEpisodes,
    'checkedAt': checkedAt?.toIso8601String(),
    'hidden': hidden,
    'hiddenAt': hiddenAt,
  };

  factory Watch.fromStore(Map<String, dynamic> m) => Watch(
    movie: m['movie'] is Map
        ? Movie.fromStore(Map<String, dynamic>.from(m['movie']))
        : Movie.unknown,
    season: (m['season'] as num?)?.toInt() ?? 1,
    episodeIndex: (m['episodeIndex'] as num?)?.toInt() ?? 0,
    episodeId: m['episodeId']?.toString() ?? '',
    episodeName: m['episodeName']?.toString() ?? '',
    positionMs: (m['positionMs'] as num?)?.toInt() ?? 0,
    durationMs: (m['durationMs'] as num?)?.toInt() ?? 0,
    updatedAt: DateTime.tryParse(m['updatedAt']?.toString() ?? ''),
    source: m['source']?.toString() ?? '',
    seenEpisodes: (m['seenEpisodes'] as num?)?.toInt() ?? 0,
    checkedAt: DateTime.tryParse(m['checkedAt']?.toString() ?? ''),
    hidden: m['hidden'] == true,
    hiddenAt: (m['hiddenAt'] as num?)?.toInt() ?? 0,
  );
}
