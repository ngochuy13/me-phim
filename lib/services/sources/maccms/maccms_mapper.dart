import '../../../models/category.dart';
import '../../../models/episode.dart';
import '../../../models/movie.dart';
import '../../json.dart';
import '../../source/source_mapper.dart';

/// Dịch một mục `list[]` của MacCMS sang model của app.
///
/// Tập nằm sẵn trong `vod_play_url` của **mọi** response `ac=detail`, nên
/// danh sách đã biết số tập **đang xem được** — dùng nó cho `type` và
/// `episodeCurrent`. `vod_remarks` không dùng được: bộ xong ghi "已完结", không
/// có số. Cả bộ gộp một file (bfzy: `vod_total: 31` mà chỉ một link) thì tổng
/// là 1, không thì lấy `vod_total` (bộ đang ra: 31/40).
class MacCmsMapper extends SourceMapper {
  const MacCmsMapper();

  @override
  Movie movie(JsonMap json) {
    final playable = playableEpisodes(json).length;
    final id = Json.text(json['vod_id']);
    return Movie(
      id: id,
      slug: id,
      title: Json.text(json['vod_name']),
      poster: Json.httpUrl(json['vod_pic']) ?? '',
      year: Json.integer(json['vod_year']),
      lang: 'Tiếng Trung',
      // Một file (phim lẻ hoặc cả bộ gộp) -> "Xem ngay"; nhiều file -> danh sách tập.
      type: playable > 1 ? 2 : 1,
      episodeTotal: _total(playable, Json.integer(json['vod_total'])),
      episodeCurrent: playable,
      genres: _genres(Json.text(json['vod_class'])),
      countries: _countries(Json.text(json['vod_area'])),
      description: _description(json),
      status: Json.integer(json['vod_isend']) == 1 ? 'Hoàn thành' : 'Đang ra',
      updatedAt: Json.date(json['vod_time']),
    );
  }

  /// `json` là một cặp `{name, url, index}` đã tách sẵn bởi [playableEpisodes].
  @override
  Episode episode(JsonMap json) => Episode(
    // Không dùng URL làm id: site đổi CDN là mất tiến độ xem của mọi tập.
    id: '${Json.integer(json['index'])}|${Json.text(json['name'])}',
    movieId: '',
    season: 1,
    index: Json.integer(json['index']),
    name: Json.text(json['name']),
    streamUrl: Json.httpUrl(json['url']),
  );

  /// Site MacCMS không có API danh mục dùng được cho một mục lẻ.
  @override
  Category category(JsonMap json) => Category(
    id: Json.text(json['type_id']),
    name: Json.text(json['type_name']),
    slug: Json.text(json['type_id']),
  );

  /// Tập phát được của một phim: `vod_play_url` là các **nhóm server** ngăn
  /// bằng `$$$` (khớp thứ tự `vod_play_from`), mỗi nhóm là `tên$url#tên$url`.
  ///
  /// Chỉ lấy nhóm đầu tiên toàn link `.m3u8`: nhóm còn lại của lzi
  /// (`liangzi`) là trang chia sẻ HTML, player không phát được. Số tập đánh
  /// theo vị trí — tên tập kiểu "全集"/"第01集上" không phải lúc nào cũng có số.
  static List<JsonMap> playableEpisodes(JsonMap json) {
    for (final group in Json.text(json['vod_play_url']).split(r'$$$')) {
      final eps = [
        for (final part in group.split('#'))
          if (part.contains(r'$')) part.split(r'$'),
      ];
      if (eps.isEmpty) continue;
      if (!eps.every((e) => e.last.trim().endsWith('.m3u8'))) continue;
      return [
        for (final (i, e) in eps.indexed)
          {'name': e.first.trim(), 'url': e.last.trim(), 'index': i + 1},
      ];
    }
    return const [];
  }

  static int _total(int playable, int declared) =>
      playable == 1 ? 1 : (declared > playable ? declared : playable);

  /// `vod_class` lặp lại tên mục ("AI漫剧") — bỏ đi, chỉ giữ thể loại thật.
  static List<String> _genres(String raw) => [
    for (final g in raw.split(RegExp(r'[,，/]')))
      if (g.trim().isNotEmpty && !g.contains('漫剧')) g.trim(),
  ];

  static List<String> _countries(String area) =>
      area.contains('大陆') || area.contains('中国')
      ? const ['Trung Quốc']
      : const [];

  /// Câu giữ chỗ "暂无简介" = chưa có mô tả.
  static final RegExp _placeholder = RegExp(r'暂无');

  static String _description(JsonMap json) {
    for (final key in ['vod_content', 'vod_blurb']) {
      final text = Json.text(json[key])
          .replaceAll(RegExp(r'<[^>]+>'), ' ')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
      if (text.isNotEmpty && !_placeholder.hasMatch(text)) return text;
    }
    return '';
  }
}
