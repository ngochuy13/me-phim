import 'package:xml/xml.dart';

import '../../../models/movie.dart';
import '../../../utils/vietnamese.dart';
import '../../api_types.dart';
import 'youtube_channels.dart';
import 'youtube_video.dart';

/// RSS kênh YouTube (Atom) -> [YouTubeVideo]; oEmbed -> [Movie] một tập.
///
/// Video chưa phải phim: [YouTubeSeries] gom các phần cùng bộ lại sau.
class YouTubeFeedParser {
  const YouTubeFeedParser();

  static const String _yt = 'http://www.youtube.com/xml/schemas/2015';
  static const String _media = 'http://search.yahoo.com/mrss/';

  /// Link xem — cũng là "link phát" của tập ([Playback.youtube]).
  static String watchUrl(String videoId) =>
      'https://www.youtube.com/watch?v=$videoId';

  /// Id video từ link [watchUrl]; rỗng nếu link không phải dạng đó.
  static String videoIdOf(String? url) =>
      Uri.tryParse(url ?? '')?.queryParameters['v'] ?? '';

  /// Ảnh 1280×720 không viền đen (`hqdefault` của RSS là 4:3 có viền, cắt
  /// vào ô poster 2:3 là thấy hai dải đen).
  static String poster(String id) => 'https://i.ytimg.com/vi/$id/hq720.jpg';
  static String backdrop(String id) =>
      'https://i.ytimg.com/vi/$id/maxresdefault.jpg';

  /// Các video trong RSS của [channel]; bỏ mục thiếu id và **Shorts** (kênh
  /// đăng Shorts quảng cáo "Phim mới: [X]. Xem ngay nhé!" — không phải phim).
  List<YouTubeVideo> parseFeed(String xml, {required YouTubeChannel channel}) {
    final XmlDocument doc;
    try {
      doc = XmlDocument.parse(xml);
    } on XmlException catch (e) {
      throw ApiException('RSS YouTube hỏng: ${e.message}');
    }
    return [
      for (final entry in doc.findAllElements('entry'))
        if (!_isShort(entry)) ?_entry(entry, channel),
    ];
  }

  static bool _isShort(XmlElement e) => e
      .findElements('link')
      .any((l) => l.getAttribute('href')?.contains('/shorts/') ?? false);

  YouTubeVideo? _entry(XmlElement e, YouTubeChannel channel) {
    final id = _text(e, 'videoId', _yt);
    if (id.isEmpty) return null;
    final group = e.getElement('group', namespaceUri: _media);
    return YouTubeVideo(
      id: id,
      title: cleanTitle(_text(e, 'title'), channel.name),
      channelId: channel.id,
      channelName: channel.name,
      description: group == null ? '' : _text(group, 'description', _media),
      published: DateTime.tryParse(_text(e, 'published')),
    );
  }

  /// Phim một tập dựng từ oEmbed (`{title, author_name}`) — chỉ còn dùng cho
  /// bản ghi "Đang xem" cũ (khoá theo id video) mà video đã trôi khỏi RSS.
  Movie fromOEmbed(String videoId, Map<String, dynamic> json) {
    final channel = json['author_name']?.toString() ?? '';
    return Movie(
      id: videoId,
      slug: videoId,
      title: cleanTitle(json['title']?.toString() ?? '', channel),
      poster: poster(videoId),
      backdrop: backdrop(videoId),
      quality: 'YouTube',
      lang: channel,
      type: 1,
      episodeTotal: 1,
      episodeCurrent: 1,
      genres: const ['Hoạt hình AI'],
    );
  }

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
