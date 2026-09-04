import '../../../models/category.dart';
import '../../../models/episode.dart';
import '../../../models/movie.dart';
import '../../json.dart';
import '../../source/source_mapper.dart';

/// Tiền tố ảnh cho `thumb_url`/`poster_url` **tương đối** (kiểu
/// `uploads/movies/...`). Đã kiểm chứng 200 image/webp qua `phimimg.com`.
/// Khác mamphim (image.tmdb.org): OPhim tự host ảnh nên không phải CDN bên thứ
/// ba, nhưng danh sách chỉ trả path; chi tiết mới trả URL tuyệt đối.
const String kOphimImageHost = 'https://phimimg.com';

/// Dịch JSON của nhóm OPhim (`phimapi.com` / `ophim1` / `kkphim` / `nguonc` —
/// mirror chung một backend).
///
/// Envelope rất khác chuẩn:
/// - Danh sách/tìm kiếm trả `data.items[]`, mỗi mục **không** có `episode_total`
///   và ảnh là path tương đối.
/// - Chi tiết trả `data.item` (không phải `data.movie`), có `episode_total`,
///   `episodes[]` và ảnh URL tuyệt đối.
class OphimMapper extends SourceMapper {
  const OphimMapper();

  @override
  Movie movie(JsonMap json) {
    // `thumb_url` ở danh sách là path tương đối, ở chi tiết là URL tuyệt đối —
    // hoàn thiện tiền tố CDN bằng _prependHost để cả hai đều ra URL dùng được.
    final thumb = _prependHost(json['thumb_url']);
    final poster = _prependHost(json['poster_url']);
    final type = _typeToInt(json['type']);
    // `id` = slug (không phải `_id`): app dùng `Movie.id` để gọi chi tiết/tập
    // qua `phim/{id}`, mà endpoint đó chỉ nhận **slug** — `_id` hex là 404
    // (đã probe). Slug là khoá bền, duy nhất nên làm khoá lưu tiến độ cũng an toàn.
    final slug = Json.text(json['slug']);
    return Movie(
      id: slug,
      slug: slug,
      title: Json.text(json['name']),
      originTitle: Json.text(json['origin_name']),
      poster: poster.isNotEmpty ? poster : thumb,
      backdrop: poster.isNotEmpty && thumb.isNotEmpty ? poster : '',
      year: Json.integer(json['year']),
      quality: Json.text(json['quality']),
      lang: Json.text(json['lang']),
      type: type,
      // Danh sách không có tổng tập; chỉ lookup được ở chi tiết. 0 = chưa biết.
      episodeTotal: Json.integer(json['episode_total']),
      episodeCurrent: _episodeCurrent(json['episode_current']),
      genres: _names(json['category']),
      countries: _names(json['country']),
      // `content` chi tiết là HTML `<p>…</p>` — bỏ thẻ cho sạch khi hiển thị.
      description: _stripHtml(Json.text(json['content'])),
      status: _statusLabel(Json.text(json['status'])),
      updatedAt: Json.date(_modified(json['modified'])),
    );
  }

  @override
  Episode episode(JsonMap json) {
    // Phân trang chi tiết: nhóm server `{server_name, server_data[]}`, mỗi tập
    // đã kèm sẵn `link_m3u8` — không cần bước resolve như mamphim.
    final name = Json.text(json['name']);
    final index = Json.integer(
      _stripDigits(name),
      or: Json.integer(json['slug']),
    );
    return Episode(
      id: '${Json.text(json['slug'])}|$name',
      movieId: '',
      // OPhim không có khái niệm mùa — server group là một, coi như mùa 1.
      // Tên server gắn sau ở backend (khối bọc ngoài `server_data`).
      season: 1,
      index: index,
      name: name,
      streamUrl: Json.httpUrl(json['link_m3u8']),
    );
  }

  @override
  Category category(JsonMap json) => Category(
    id: Json.text(json['_id']),
    name: Json.text(json['name']),
    slug: Json.text(json['slug']),
  );

  /// `type` của OPhim là chuỗi `'series'`/`'single'`; app dùng số 2 = bộ / 1 = lẻ.
  static int _typeToInt(dynamic raw) => switch (raw?.toString()) {
    'single' => 1,
    'series' => 2,
    _ => 2, // Mặc định phim bộ — an toàn hơn, không làm mất khả năng phát.
  };

  /// `episode_current` như "Tập 22" / "Full". "Full" -> 0 (không có số).
  static int _episodeCurrent(dynamic raw) =>
      Json.integer(_stripDigits(raw?.toString() ?? ''));

  static String? _stripDigits(String s) {
    final digits = s.replaceAll(RegExp(r'[^\d]'), '');
    return digits.isEmpty ? null : digits;
  }

  static String _modified(dynamic modified) =>
      modified is Map ? Json.text(modified['time']) : Json.text(modified);

  /// Nối tiền tố CDN nếu là path tương đối; giữ nguyên nếu đã là URL tuyệt đối.
  static String _prependHost(dynamic raw) {
    final url = raw?.toString().trim() ?? '';
    if (url.isEmpty) return '';
    if (url.startsWith('http://') || url.startsWith('https://')) return url;
    return '$kOphimImageHost/$url';
  }

  static List<String> _names(dynamic raw) => (raw is List ? raw : const [])
      .map((e) => Json.text(e is Map ? e['name'] : e))
      .where((e) => e.isNotEmpty)
      .toList();

  /// `ongoing` / `completed` -> nhãn tiếng Việt (same as mamphim, giữ nhất quán).
  static String _statusLabel(String status) => switch (status.toLowerCase()) {
    'ongoing' || 'updating' => 'Đang ra',
    'completed' || 'full' => 'Hoàn thành',
    _ => status,
  };

  /// Bỏ thẻ HTML đơn giản (nội dung OPhim chỉ có `<p>`/`<br>`).
  static String _stripHtml(String html) => html
      .replaceAll(RegExp(r'<[^>]+>'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}
