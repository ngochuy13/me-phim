/// Một bộ phim, đã chuẩn hoá về dạng dùng chung cho mọi nguồn.
///
/// Model thuần dữ liệu — việc dịch JSON của từng nguồn nằm ở `SourceMapper`.
class Movie {
  final String id;

  /// Đường dẫn tĩnh trên trang web (để mở lại nếu cần). Không phải khoá.
  final String slug;
  final String title;

  /// Tên gốc (nước ngoài) — hiện như nhãn phụ trên màn chi tiết.
  final String originTitle;
  final String poster;
  final String backdrop;
  final int year;
  final String quality;
  final String lang;

  /// Loại phim: 1 = phim lẻ, 2 = phim bộ.
  final int type;
  final int episodeTotal;

  /// Số tập đã ra (để hiện "Tập X/Y" trên thẻ).
  final int episodeCurrent;
  final List<String> genres;
  final List<String> countries;
  final String description;
  final String status;
  final DateTime? updatedAt;

  const Movie({
    required this.id,
    required this.title,
    required this.slug,
    this.originTitle = '',
    this.poster = '',
    this.backdrop = '',
    this.year = 0,
    this.quality = '',
    this.lang = '',
    this.type = 2,
    this.episodeTotal = 0,
    this.episodeCurrent = 0,
    this.genres = const [],
    this.countries = const [],
    this.description = '',
    this.status = '',
    this.updatedAt,
  });

  /// Phim rỗng — dùng khi nguồn trả mục "Đang xem" thiếu thông tin phim.
  static const Movie unknown = Movie(id: '', slug: '', title: '');

  bool get hasSeries => type == 2;

  /// Nhãn tiến độ tập để vẽ lên thẻ, vd "Tập 9/24" hay "Phim lẻ".
  String get episodeLabel {
    if (!hasSeries) return 'Phim lẻ';
    if (episodeTotal > 0) return 'Tập $episodeCurrent/$episodeTotal';
    if (episodeCurrent > 0) return 'Tập $episodeCurrent';
    return '';
  }

  /// Năm hiển thị trên thẻ (0 -> chuỗi rỗng, không in "Năm 0").
  String get yearLabel => year > 0 ? year.toString() : '';

  // ----- Lưu gọn cho lịch sử xem cục bộ (chỉ giữ trường cần render/mở lại) -----

  Map<String, dynamic> toStore() => {
    'id': id,
    'slug': slug,
    'title': title,
    'originTitle': originTitle,
    'poster': poster,
    'year': year,
    'quality': quality,
    'lang': lang,
    'type': type,
    'episodeTotal': episodeTotal,
    'episodeCurrent': episodeCurrent,
  };

  /// Bản gọn để đổi key lưu JSON — ngoài [toStore], giữ thêm [countries],
  /// [genres] (thẻ meta) và backdrop/description/status để trang chi tiết vẫn
  /// đỡ bị trống khi mở từ cache mà mạng kém.
  Map<String, dynamic> toCache() => {
    ...toStore(),
    'countries': countries,
    'genres': genres,
    'backdrop': backdrop,
    'description': description,
    'status': status,
  };

  factory Movie.fromStore(Map<String, dynamic> m) => Movie(
    id: m['id']?.toString() ?? '',
    slug: m['slug']?.toString() ?? '',
    title: m['title']?.toString() ?? '',
    originTitle: m['originTitle']?.toString() ?? '',
    poster: m['poster']?.toString() ?? '',
    year: (m['year'] as num?)?.toInt() ?? 0,
    quality: m['quality']?.toString() ?? '',
    lang: m['lang']?.toString() ?? '',
    type: (m['type'] as num?)?.toInt() ?? 2,
    episodeTotal: (m['episodeTotal'] as num?)?.toInt() ?? 0,
    episodeCurrent: (m['episodeCurrent'] as num?)?.toInt() ?? 0,
  );

  /// Khôi phục từ cache feed — giống [Movie.fromStore] nhưng còn đọc cả
  /// [countries]/[genres] đã lưu qua [toCache] để thẻ hiện meta đủ.
  factory Movie.fromCache(Map<String, dynamic> m) {
    final base = Movie.fromStore(m);
    return Movie(
      id: base.id,
      slug: base.slug,
      title: base.title,
      originTitle: base.originTitle,
      poster: base.poster,
      year: base.year,
      quality: base.quality,
      lang: base.lang,
      type: base.type,
      episodeTotal: base.episodeTotal,
      episodeCurrent: base.episodeCurrent,
      genres: List<String>.from(m['genres'] is List ? m['genres'] : const []),
      countries: List<String>.from(
        m['countries'] is List ? m['countries'] : const [],
      ),
      backdrop: m['backdrop']?.toString() ?? base.backdrop,
      description: m['description']?.toString() ?? base.description,
      status: m['status']?.toString() ?? base.status,
    );
  }
}
