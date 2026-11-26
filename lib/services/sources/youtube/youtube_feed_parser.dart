import 'package:xml/xml.dart';

import '../../../models/movie.dart';
import '../../../utils/vietnamese.dart';
import '../../api_types.dart';

/// RSS kênh YouTube (Atom) / oEmbed -> [Movie].
///
/// Mỗi video là một "phim lẻ" một tập: các kênh AI đăng bản gộp cả bộ (1–14
/// giờ) thành một video, phần sau là video khác với tên khác.
class YouTubeFeedParser {
  const YouTubeFeedParser();

  static const String _yt = 'http://www.youtube.com/xml/schemas/2015';
  static const String _media = 'http://search.yahoo.com/mrss/';

  /// Link xem — cũng là "link phát" của tập ([Playback.youtube]).
  static String watchUrl(String videoId) =>
      'https://www.youtube.com/watch?v=$videoId';

  /// Ảnh 1280×720 không viền đen (`hqdefault` của RSS là 4:3 có viền, cắt
  /// vào ô poster 2:3 là thấy hai dải đen).
  static String _poster(String id) => 'https://i.ytimg.com/vi/$id/hq720.jpg';
  static String _backdrop(String id) =>
      'https://i.ytimg.com/vi/$id/maxresdefault.jpg';

  /// Các video trong RSS của một kênh; mục thiếu id bị bỏ.
  List<Movie> parseFeed(String xml, {required String channelName}) {
    final XmlDocument doc;
    try {
      doc = XmlDocument.parse(xml);
    } on XmlException catch (e) {
      throw ApiException('RSS YouTube hỏng: ${e.message}');
    }
    return [
      for (final entry in doc.findAllElements('entry'))
        ?_entry(entry, channelName),
    ];
  }

  Movie? _entry(XmlElement e, String channelName) {
    final id = _text(e, 'videoId', _yt);
    if (id.isEmpty) return null;
    final published = DateTime.tryParse(_text(e, 'published'));
    final group = e.getElement('group', namespaceUri: _media);
    final description = group == null
        ? ''
        : _text(group, 'description', _media);
    return _movie(
      id: id,
      title: _text(e, 'title'),
      channel: channelName,
      description: description,
      published: published,
    );
  }

  /// Phim dựng từ oEmbed (`{title, author_name}`) — dùng khi mở lại video đã
  /// trôi khỏi 15 mục RSS (vd từ tab "Đang xem").
  Movie fromOEmbed(String videoId, Map<String, dynamic> json) => _movie(
    id: videoId,
    title: json['title']?.toString() ?? '',
    channel: json['author_name']?.toString() ?? '',
  );

  Movie _movie({
    required String id,
    required String title,
    required String channel,
    String description = '',
    DateTime? published,
  }) => Movie(
    id: id,
    slug: id,
    title: cleanTitle(title, channel),
    poster: _poster(id),
    backdrop: _backdrop(id),
    year: published?.year ?? 0,
    quality: 'YouTube',
    lang: channel,
    type: 1,
    episodeTotal: 1,
    episodeCurrent: 1,
    genres: const ['Hoạt hình AI'],
    description: description.trim(),
    updatedAt: published,
  );

  /// Bỏ đuôi tên kênh mà kênh tự gắn vào tên video: "Tôi Cùng Nữ Hoàng
  /// Zombie | Đậu Đậu Vietsub" -> "Tôi Cùng Nữ Hoàng Zombie". Đuôi khác tên
  /// kênh (vd "| Full Version") thì giữ — đó là thông tin của video.
  static String cleanTitle(String title, String channel) {
    final t = title.trim();
    if (channel.isEmpty) return t;
    final cut = t.lastIndexOf(RegExp(r'\s(\||l)\s'));
    if (cut <= 0) return t;
    final tail = t.substring(cut + 3);
    if (_compact(tail) != _compact(channel)) return t;
    return t.substring(0, cut).trim();
  }

  /// So tên kênh bỏ cả khoảng trắng: kênh "Su Mio" ký tên video là "Sumio".
  static String _compact(String s) => foldForMatch(s).replaceAll(' ', '');

  static String _text(XmlElement parent, String name, [String? ns]) =>
      parent.getElement(name, namespaceUri: ns)?.innerText.trim() ?? '';
}
