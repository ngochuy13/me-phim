import '../../models/movie.dart';
import '../../utils/vietnamese.dart';

/// Vân tay nhận ra "cùng một phim" giữa các nguồn khác nhau.
///
/// Khó hơn truyện chữ ở hai chỗ:
///
/// * Cùng một phim mang **hai cái tên**: nguồn Việt ghi "Thanh Gươm Diệt Quỷ",
///   Jikan/Kitsu ghi "Kimetsu no Yaiba". Nên vân tay giữ **tập tên** (tên hiển
///   thị + tên gốc) và chỉ cần giao nhau là khớp.
/// * Năm phát hành lệch nhau giữa các cơ sở dữ liệu (chiếu Nhật vs chiếu quốc
///   tế), nên cho phép lệch một năm thay vì bắt bằng đúng.
class MovieFingerprint {
  /// Tên hiển thị + tên gốc, đã chuẩn hoá (bỏ dấu, bỏ dấu câu).
  final Set<String> names;

  /// Năm phát hành. `0` = nguồn không trả — coi như "chưa biết", không phải
  /// "năm 0", nên khớp với mọi năm.
  final int year;

  const MovieFingerprint({required this.names, required this.year});

  factory MovieFingerprint.of(Movie m) => MovieFingerprint(
    names: {
      for (final raw in [m.title, m.originTitle])
        if (foldForMatch(raw).isNotEmpty) foldForMatch(raw),
    },
    year: m.year,
  );

  /// Không có tên nào để so — nguồn trả thẻ hỏng.
  ///
  /// Phải chặn riêng: tập rỗng giao với tập rỗng vẫn là rỗng nên thực ra không
  /// khớp được, nhưng chặn từ đầu cho rõ ý và khỏi tốn vòng lặp.
  bool get isBlank => names.isEmpty;

  /// Chênh lệch năm còn chấp nhận được giữa hai cơ sở dữ liệu.
  static const _kYearSlack = 1;

  bool matches(MovieFingerprint other) {
    if (!names.any(other.names.contains)) return false;
    if (year == 0 || other.year == 0) return true; // một bên chưa biết
    return (year - other.year).abs() <= _kYearSlack;
  }
}

/// Gộp phim trùng giữa các nguồn, **có nhớ qua từng lượt tải**.
///
/// Đây là chỗ app phim ăn tiền: 7/9 nguồn chỉ có metadata (Jikan, Kitsu,
/// AniList, OMDb, TVMaze, Cinemeta, Episodate) và **không phát được**, còn
/// mamphim/ophim phát được nhưng mô tả nghèo. Gộp lại thì thẻ có mô tả đẹp của
/// bên này và link xem của bên kia.
class MovieMerger {
  MovieMerger({
    required this.canStream,
    this.preferredSourceId,
    this.requireStream = false,
  });

  /// Nguồn này có phát được phim không (`SourceCapabilities.streams`).
  final bool Function(String sourceId) canStream;

  /// Nguồn người dùng chọn ở tab Nguồn — ưu tiên làm bản đại diện, **nhưng chỉ
  /// khi nó phát được**: mở thẻ ra mà không bấm xem được thì ưu tiên vô nghĩa.
  final String? preferredSourceId;

  /// Bỏ hẳn phim mà **không nguồn nào** đang bật phát được.
  ///
  /// Bật ở trang chủ: một màn hình toàn phim bấm vào rồi mới biết không xem
  /// được là tệ hơn một trang chủ ngắn. Tắt ở tìm kiếm — gõ đúng tên phim mà
  /// app bảo "không có" thì còn tệ hơn nữa.
  final bool requireStream;

  /// Vân tay đã phát ra, gom theo từng tên để tra trong nhóm nhỏ.
  final Map<String, List<MovieFingerprint>> _emitted = {};

  void reset() => _emitted.clear();

  /// Gộp [batch] rồi loại những phim đã phát ra trước đó.
  List<Movie> take(List<Movie> batch) {
    final groups = <_Group>[];
    final byName = <String, List<_Group>>{};

    for (final movie in batch) {
      final print = MovieFingerprint.of(movie);
      if (print.isBlank) continue; // thẻ hỏng, không có gì để hiện
      if (_alreadyEmitted(print)) continue;
      final hit = _findGroup(byName, print);
      if (hit != null) {
        hit.add(movie);
        continue;
      }
      final group = _Group(print, movie);
      groups.add(group);
      // Đăng ký nhóm dưới **mọi** tên của nó: bản sau có thể tới bằng tên gốc
      // trong khi bản đầu tới bằng tên tiếng Việt.
      for (final name in print.names) {
        (byName[name] ??= []).add(group);
      }
    }

    final out = <Movie>[];
    for (final group in groups) {
      final playable = group.versions.any((v) => canStream(v.sourceId));
      if (requireStream && !playable) continue;
      // Chỉ nhớ những phim thật sự phát ra: phim bị loại vì chưa xem được có
      // thể xem được ở lượt sau (một nguồn phát vừa trả kết quả về).
      for (final name in group.print.names) {
        (_emitted[name] ??= []).add(group.print);
      }
      out.add(group.collapse(preferredSourceId, canStream));
    }
    return out;
  }

  bool _alreadyEmitted(MovieFingerprint print) {
    for (final name in print.names) {
      for (final seen in _emitted[name] ?? const <MovieFingerprint>[]) {
        if (seen.matches(print)) return true;
      }
    }
    return false;
  }

  static _Group? _findGroup(
    Map<String, List<_Group>> byName,
    MovieFingerprint print,
  ) {
    for (final name in print.names) {
      for (final g in byName[name] ?? const <_Group>[]) {
        if (g.print.matches(print)) return g;
      }
    }
    return null;
  }
}

/// Một nhóm các bản cùng một phim đến từ nhiều nguồn.
class _Group {
  final MovieFingerprint print;
  final List<Movie> versions;

  _Group(this.print, Movie first) : versions = [first];

  void add(Movie m) => versions.add(m);

  /// Một thẻ đại diện cho cả nhóm.
  ///
  /// Thứ tự ưu tiên chọn bản đại diện: nguồn người dùng chọn (nếu phát được) ->
  /// nguồn phát được đầu tiên -> bản đầu. **Phát được đứng trước sở thích** vì
  /// bấm vào thẻ là để xem; metadata của các nguồn kia vẫn được vá vào.
  Movie collapse(String? preferredSourceId, bool Function(String) canStream) {
    if (versions.length == 1) return versions.first;
    final rep = _representative(preferredSourceId, canStream);
    final others = [
      for (final v in versions)
        if (!identical(v, rep)) v,
    ];
    var merged = rep;
    for (final other in others) {
      merged = merged.fillGapsFrom(other);
    }
    return merged.withOrigin(
      rep.sourceId,
      mirrors: [for (final o in others) o.withOrigin(o.sourceId)],
    );
  }

  Movie _representative(String? preferred, bool Function(String) canStream) {
    if (preferred != null) {
      for (final v in versions) {
        if (v.sourceId == preferred && canStream(v.sourceId)) return v;
      }
    }
    for (final v in versions) {
      if (canStream(v.sourceId)) return v;
    }
    return versions.first;
  }
}
