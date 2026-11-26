import '../../../models/episode.dart';
import '../../../models/movie.dart';
import 'youtube_title.dart';
import 'youtube_video.dart';

/// Một phần của bộ: video + cách tên video đánh số.
class YouTubePart {
  const YouTubePart(this.video, this.title);

  final YouTubeVideo video;
  final YouTubeTitle title;
}

/// Các video **cùng kênh, cùng tên bộ** gom lại, xếp theo thứ tự phần.
///
/// Kênh AI đăng mỗi phần thành một video riêng ("Phần 1", "Phần 2"…), trên
/// YouTube xem xong một phần rất khó tìm phần sau. Gom lại thì một thẻ phim =
/// một bộ, mỗi phần là một tập.
class YouTubeSeries {
  YouTubeSeries._(this.id, this.parts);

  /// `<id kênh>~<khoá tên bộ>` — khác hẳn id video (không có `~`), nên
  /// [isSeriesId] tách được bản ghi "Đang xem" cũ (id video) với bộ.
  final String id;

  /// Đã xếp: phần/mùa, rồi tập bắt đầu, rồi ngày đăng.
  final List<YouTubePart> parts;

  static const String _sep = '~';

  static bool isSeriesId(String id) => id.contains(_sep);

  /// Id bộ mà [v] thuộc về.
  static String idOf(YouTubeVideo v) => _idOf(v, _title(v));

  static String _idOf(YouTubeVideo v, YouTubeTitle t) =>
      '${v.channelId}$_sep${t.key}';

  static YouTubeTitle _title(YouTubeVideo v) =>
      YouTubeTitle.parse(v.title, channel: v.channelName);

  YouTubePart get first => parts.first;

  /// Phần đăng gần nhất — quyết định bộ nằm đâu trong danh sách "mới".
  DateTime? get updatedAt => parts
      .map((p) => p.video.published)
      .whereType<DateTime>()
      .fold<DateTime?>(null, (a, b) => a == null || b.isAfter(a) ? b : a);

  /// Tập thứ [index] (1-based) của bộ, `null` nếu ngoài khoảng.
  YouTubePart? partAt(int index) =>
      index >= 1 && index <= parts.length ? parts[index - 1] : null;

  /// Thẻ phim của bộ: ảnh của phần đầu, mô tả của phần đầu có mô tả (video
  /// tìm thêm trong kênh không có), ngày của phần mới nhất.
  /// [id] thay id bộ — cho bản ghi cũ khoá theo id video.
  Movie toMovie({
    required String Function(String videoId) poster,
    required String Function(String videoId) backdrop,
    String? id,
  }) {
    final head = first.video;
    final updated = updatedAt;
    return Movie(
      id: id ?? this.id,
      slug: head.id,
      title: first.title.series,
      poster: poster(head.id),
      backdrop: backdrop(head.id),
      year: updated?.year ?? 0,
      quality: 'YouTube',
      lang: head.channelName,
      type: parts.length > 1 ? 2 : 1,
      episodeTotal: parts.length,
      episodeCurrent: parts.length,
      genres: const ['Hoạt hình AI'],
      description: parts
          .map((p) => p.video.description.trim())
          .firstWhere((d) => d.isNotEmpty, orElse: () => ''),
      updatedAt: updated,
    );
  }

  /// Mỗi phần là một tập; [Episode.id] mang id video để màn phát mở thẳng.
  List<Episode> episodes(String Function(String videoId) watchUrl) => [
    for (final (i, p) in parts.indexed)
      Episode(
        id: p.video.id,
        movieId: id,
        season: 1,
        index: i + 1,
        name: p.title.label ?? _unnumbered(p, i),
        streamUrl: watchUrl(p.video.id),
      ),
  ];

  /// Gom [videos] (mọi kênh) thành bộ. Thứ tự trả về: bộ có phần mới đăng gần
  /// nhất lên đầu.
  static List<YouTubeSeries> group(Iterable<YouTubeVideo> videos) {
    final byKey = <String, List<YouTubePart>>{};
    for (final v in videos) {
      final title = _title(v);
      (byKey[_idOf(v, title)] ??= []).add(YouTubePart(v, title));
    }
    final series = [
      for (final MapEntry(:key, :value) in byKey.entries)
        YouTubeSeries._(key, value..sort(_byPart)),
    ];
    return series..sort(
      (a, b) =>
          (b.updatedAt ?? DateTime(0)).compareTo(a.updatedAt ?? DateTime(0)),
    );
  }

  String _unnumbered(YouTubePart p, int i) {
    if (parts.length == 1) return 'Full';
    return _isFinale(p) ? 'Phần cuối' : 'Phần ${i + 1}';
  }

  /// Video chỉ ghi "End" (không số) là đoạn kết, đứng sau mọi phần có số.
  static bool _isFinale(YouTubePart p) =>
      p.title.ended && p.title.label == null;

  /// Phần chưa đánh số (bản "Full" đầu tiên) đứng trước phần có số; đoạn kết
  /// chỉ ghi "End" đứng cuối.
  static int _byPart(YouTubePart a, YouTubePart b) {
    final finale = (_isFinale(a) ? 1 : 0).compareTo(_isFinale(b) ? 1 : 0);
    if (finale != 0) return finale;
    final season = (a.title.season ?? 0).compareTo(b.title.season ?? 0);
    if (season != 0) return season;
    final sub = (a.title.subPart ?? 0).compareTo(b.title.subPart ?? 0);
    if (sub != 0) return sub;
    final ep = (a.title.episode ?? 0).compareTo(b.title.episode ?? 0);
    if (ep != 0) return ep;
    return (a.video.published ?? DateTime(0)).compareTo(
      b.video.published ?? DateTime(0),
    );
  }
}
