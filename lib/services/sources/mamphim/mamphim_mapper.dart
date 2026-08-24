import '../../../models/category.dart';
import '../../../models/episode.dart';
import '../../../models/movie.dart';
import '../../json.dart';
import '../../source/source_mapper.dart';

/// Tiền tố cho ảnh path tương đối (kiểu TMDB `/xxxx.jpg`). Đã kiểm chứng 200
/// image/jpeg — dùng chung cho poster lẫn backdrop.
const String kMamphimImageHost = 'https://image.tmdb.org/t/p/w500';

/// Dịch JSON của `api.mamphim.site` (envelope `{status, result}`, camelCase,
/// id là `public_id`/`_id`).
class MamphimMapper extends SourceMapper {
  const MamphimMapper();

  @override
  Movie movie(JsonMap json) {
    final images = json['images'];
    final posters = images is Map ? _imageList(images['posters']) : const [];
    final backdrops = images is Map
        ? _imageList(images['backdrops'])
        : const [];
    return Movie(
      id: Json.text(json['public_id'], or: Json.text(json['_id'])),
      slug: Json.text(json['slug']),
      title: Json.text(json['title'], or: Json.text(json['original_title'])),
      originTitle: Json.text(json['original_title']),
      poster: posters.isNotEmpty ? posters.first : '',
      backdrop: backdrops.isNotEmpty ? backdrops.first : '',
      year: Json.integer(json['year']),
      quality: Json.text(json['quality']),
      lang: _lang(json['lang']),
      type: Json.integer(json['type'], or: 2),
      episodeTotal: Json.integer(json['total_episodes']),
      episodeCurrent: _episodeCurrent(
        json['latest_episode'],
        json['episode_current'],
      ),
      genres: _names(json['genres']),
      countries: _names(json['countries']),
      description: Json.text(json['overview']),
      status: _statusLabel(json['status']?.toString()),
      updatedAt: Json.date(json['published_at'] ?? json['updated_at']),
    );
  }

  /// `latest_episode` là map `{season: số tập}`; `episode_current` như "Tập 9".
  /// Ưu tiên số từ map (chính xác cho phim nhiều mùa), fallback về chuỗi.
  static int _episodeCurrent(dynamic latestEpisode, dynamic episodeCurrent) {
    if (latestEpisode is Map && latestEpisode.isNotEmpty) {
      return Json.integer(latestEpisode.values.first);
    }
    return Json.integer(
      episodeCurrent?.toString().replaceAll(RegExp(r'[^\d]'), ''),
    );
  }

  static String _lang(dynamic raw) {
    // `lang` có thể là chuỗi ("Vietsub") hoặc list (`lang_key`).
    if (raw is List && raw.isNotEmpty) {
      for (final e in raw) {
        final s = e?.toString();
        if (s != null && s.isNotEmpty) return s;
      }
      return '';
    }
    return Json.text(raw);
  }

  static List<String> _names(dynamic raw) => (raw is List ? raw : const [])
      .map((e) => Json.text(e is Map ? e['name'] : e))
      .where((e) => e.isNotEmpty)
      .toList();

  static List<String> _imageList(dynamic raw) {
    if (raw is! List) return const [];
    return raw
        .map((e) {
          final path = e is Map ? e['path']?.toString() : null;
          if (path == null || path.isEmpty) return null;
          if (path.startsWith('http')) return path;
          // Path tương đối -> nối host ảnh TMDB (đã kiểm chứng trong recon).
          return '$kMamphimImageHost$path';
        })
        .whereType<String>()
        .toList();
  }

  /// `On Going` / `Completed` -> nhãn tiếng Việt.
  static String _statusLabel(String? status) => switch (status?.toLowerCase()) {
    'on going' || 'updating' => 'Đang ra',
    'completed' || 'full' => 'Hoàn thành',
    null || '' => '',
    final s => s,
  };

  @override
  Episode episode(JsonMap json) {
    // Tập lấy từ `seasons` — mỗi tập có `episode_number`, `name`, `versions[]`.
    final season = Json.integer(json['season_number'], or: 1);
    final index = Json.integer(
      json['episode_number'],
      or: Json.integer(json['name']),
    );
    return Episode(
      id: Json.text(json['_id']),
      movieId: '',
      season: season,
      index: index,
      name: Json.text(json['name'], or: index.toString()),
      serverName: _serverName(json['versions']),
    );
  }

  /// Tên server từ `versions[]` — hiện người dùng biết nguồn phát là gì.
  static String _serverName(dynamic versions) {
    if (versions is! List || versions.isEmpty) return '';
    final first = versions.first;
    return first is Map ? Json.text(first['name']) : '';
  }

  /// Tập đã bóc được link m3u8 từ trang player embed — dựng bản có stream.
  Episode episodeWithStream(Episode ep, dynamic dataJson) {
    // `data` của embed có `episode.link`, `qualitySources[].url`, `otherServers[]`.
    final quality = dataJson is Map
        ? Json.httpUrl(dataJson['qualitySources'])
        : null;
    final epLink = dataJson is Map ? Json.httpUrl(dataJson['episode']) : null;
    return ep.withStream(quality ?? epLink);
  }

  @override
  Category category(JsonMap json) => Category(
    id: Json.text(json['_id']),
    name: Json.text(json['name']),
    slug: Json.text(json['slug']),
  );
}
