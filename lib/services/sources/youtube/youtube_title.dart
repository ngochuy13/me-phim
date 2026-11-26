import '../../../utils/vietnamese.dart';

/// Tên video YouTube tách thành **tên bộ** + **phần nào của bộ**.
///
/// Mỗi kênh đánh số một kiểu, nên đây là luật rút từ tên thật của các kênh
/// trong `kYouTubeAiChannels` (11/2026):
/// - đầu tên: `MÙA 1| X`, `Phần 1- 2 | X`, `Full Version 2 l X`, `Full P2 01~247 | X`,
///   `[Full-S1] X`, `FULL | Số 2 | X`, `Phần 2 ( End) X`;
/// - đuôi tên: `X - Tập 13-20 | phụ đề`, `X | P1 | 3H`, `X | Tập 13 - 14`, `X Phần 1`;
/// - tên bộ trong ngoặc vuông: `[X] Tập 121-125: phụ đề`, `[X] Tập 31 (END Mùa 2)`.
///
/// Đoạn chỉ có dấu hiệu (`7H`, `Full`, `10 GIỜ THỎA MÃN`) bị bỏ. Tên bộ là đoạn
/// nội dung **đầu tiên**: các đoạn sau thường là phụ đề đổi theo từng phần.
class YouTubeTitle {
  const YouTubeTitle({
    required this.series,
    this.season,
    this.seasonWord = 'Phần',
    this.seasonExtra = '',
    this.subPart,
    this.episode,
    this.episodeEnd,
    this.ended = false,
  });

  /// Tên bộ để hiện trên thẻ.
  final String series;

  /// Số phần/mùa (`Phần 2`, `Mùa 3`, `P1`, `S2`, `Version 2`, `Số 2`).
  final int? season;

  /// "Phần" hay "Mùa" — giữ đúng chữ kênh dùng cho nhãn tập.
  final String seasonWord;

  /// Phần gộp kèm theo: `+10` của `Mùa 9 + 10`, `–2` của `Phần 1- 2`.
  final String seasonExtra;

  /// Phần con trong một phần: `Phần 6-P4 (881-940)` -> phần 6, phần con 4.
  final int? subPart;

  /// Tập bắt đầu / kết thúc của đoạn (`Tập 13-20`, `Full 1-80`).
  final int? episode;
  final int? episodeEnd;

  /// Kênh ghi `END` / `Hết` — phần cuối của bộ.
  final bool ended;

  /// Khoá so khớp giữa các phần: bỏ dấu, hoa thường, dấu câu.
  String get key => foldForMatch(series).replaceAll(' ', '-');

  /// Nhãn phần: "Mùa 2 · Tập 31 · Hết", `null` khi tên không đánh số.
  String? get label {
    final parts = [
      if (season != null) '$seasonWord $season$seasonExtra',
      if (subPart != null) 'P$subPart',
      if (episode != null)
        episodeEnd == null ? 'Tập $episode' : 'Tập $episode–$episodeEnd',
    ];
    if (parts.isEmpty) return null;
    return [...parts, if (ended) 'Hết'].join(' · ');
  }

  static final RegExp _bracket = RegExp(r'^\[([^\]]+)\]\s*');
  static final RegExp _split = RegExp(r'\s*[|•]\s*|\s+l\s+');

  /// Đoạn chỉ gồm dấu hiệu: bỏ hết các từ này mà chỉ còn dấu câu.
  static final RegExp _markerWords = RegExp(
    r'\b(?:full|version|end|tổng hợp)\b|thỏa mãn|hoàn tất|trọn bộ'
    r'|(?<!\p{L})(?:bộ|hết|dài|giờ|tiếng)(?!\p{L})'
    r'|(?<!\p{L})(?:phần|mùa|tập|số|season|part|[ps])\s*\d+|\d+\s*h(?:\s*\d+)?\b|\d+',
    unicode: true,
  );
  static final RegExp _onlyPunct = RegExp(r'^[\s\-~+–:()\[\],.!]*$');

  static final RegExp _leading = RegExp(
    r'^(?:\(\s*full\s*\)|full\b)?\s*'
    r'(?:(?<!\p{L})(?:phần|mùa|tập|version|part|p)\s*\d+(?:\s*[-~+–]\s*\d+)*'
    r'\s*(?:\([^)]*\))?\s*[-–]?\s*)*[-–:,]?\s*',
    unicode: true,
  );
  static final RegExp _trailing = RegExp(
    r'\s*[-–:,]?\s*(?<!\p{L})(?:phần|mùa|tập|part|p)\s*\d+(?:\s*[-~+–]\s*\d+)*'
    r'\s*(?:\(?\s*end\s*\)?)?$',
    unicode: true,
  );

  static final RegExp _seasonRe = RegExp(
    r'(?<!\p{L})(phần|mùa|season|version|số|part|[ps])\s*-?\s*(\d+)((?:\s*[-~+–]\s*\d+)*)',
    unicode: true,
  );
  static final RegExp _episodeRe = RegExp(
    r'tập\s*(\d+)(?:\s*[-~–]\s*(\d+))?',
    unicode: true,
  );
  static final RegExp _rangeRe = RegExp(
    r'(?<!\p{L})(\d+)\s*[-~]\s*(\d+)\b',
    unicode: true,
  );
  static final RegExp _endRe = RegExp(
    r'(?<!\p{L})(?:end|hết)(?!\p{L})|hoàn tất',
    unicode: true,
  );

  /// [title] đã bỏ đuôi tên kênh; [channel] để bỏ nốt chữ ký kiểu `•Kênh`.
  static YouTubeTitle parse(String title, {String channel = ''}) {
    var rest = title.trim();
    String? series;
    final markers = StringBuffer();

    final bracket = _bracket.firstMatch(rest);
    if (bracket != null) {
      final inner = bracket.group(1)!.trim();
      rest = rest.substring(bracket.end);
      if (_isMarkers(inner.toLowerCase().replaceAll('-', ' '))) {
        markers.write(' ${inner.toLowerCase()}');
      } else {
        series = inner;
        // Dấu hiệu nằm trước dấu `:` (sau đó là phụ đề của phần).
        final colon = rest.indexOf(':');
        markers.write(' ${colon < 0 ? rest : rest.substring(0, colon)}');
      }
    }

    final channelKey = _compact(channel);
    for (final raw in rest.split(_split)) {
      final seg = raw.trim();
      if (seg.isEmpty ||
          (channelKey.isNotEmpty && _compact(seg) == channelKey)) {
        continue;
      }
      final low = seg.toLowerCase();
      if (_isMarkers(low)) {
        markers.write(' $low');
        continue;
      }
      if (series != null) continue; // đoạn nội dung sau = phụ đề
      series = _stripMarkers(seg, markers);
    }

    final m = markers.toString().toLowerCase();
    final [season, sub, ...] = [..._seasonRe.allMatches(m), null, null];
    final ep = _episodeRe.firstMatch(m);
    final range = ep == null && season == null ? _rangeRe.firstMatch(m) : null;
    final name = _tidy(series ?? '', channelKey);
    return YouTubeTitle(
      series: name.isEmpty ? title.trim() : name,
      season: _int(season?.group(2)),
      seasonWord: switch (season?.group(1)) {
        'mùa' || 'season' || 's' => 'Mùa',
        _ => 'Phần',
      },
      seasonExtra: (season?.group(3) ?? '')
          .replaceAll(' ', '')
          .replaceAll(RegExp('[-~]'), '–'),
      subPart: _int(sub?.group(2)),
      episode: _int(ep?.group(1) ?? range?.group(1)),
      episodeEnd: _int(ep?.group(2) ?? range?.group(2)),
      ended: _endRe.hasMatch(m),
    );
  }

  /// Cắt dấu hiệu ở đầu/đuôi một đoạn nội dung (`Phần 2 ( End) X`, `X - Tập 20`)
  /// và dồn chúng vào [markers]. Dấu hiệu nằm **giữa** tên thì giữ (vd
  /// "Bắt Đầu Từ Con Số 0" là tên bộ, không phải "Số 0").
  static String _stripMarkers(String seg, StringBuffer markers) {
    var low = seg.toLowerCase();
    // Chữ hoa/thường có độ dài khác (hiếm) thì không dám cắt theo vị trí.
    if (low.length != seg.length) return seg;
    var out = seg;
    final lead = _leading.firstMatch(low);
    if (lead != null && lead.end > 0 && lead.end < low.length) {
      markers.write(' ${low.substring(0, lead.end)}');
      out = out.substring(lead.end);
      low = low.substring(lead.end);
    }
    final tail = _trailing.firstMatch(low);
    if (tail != null && tail.start > 0) {
      markers.write(' ${low.substring(tail.start)}');
      out = out.substring(0, tail.start);
    }
    return out.replaceAll(RegExp(r'[\s\-–:,]+$'), '').trim();
  }

  static bool _isMarkers(String low) =>
      _onlyPunct.hasMatch(low.replaceAll(_markerWords, ''));

  static final RegExp _edgePunct = RegExp(r'^[\s\-–:,【「]+|[\s\-–:,】」]+$');
  static final RegExp _dashTail = RegExp(r'\s[-–]\s([^-–]+)$');

  /// Bỏ dấu câu/ngoặc 【】 ở hai đầu và chữ ký kiểu "Tên - Kênh".
  static String _tidy(String name, String channelKey) {
    var out = name.replaceAll(_edgePunct, '');
    final tail = _dashTail.firstMatch(out);
    if (tail != null && _compact(tail.group(1)!) == channelKey) {
      out = out.substring(0, tail.start).replaceAll(_edgePunct, '');
    }
    return out;
  }

  static String _compact(String s) => foldForMatch(s).replaceAll(' ', '');

  static int? _int(String? s) => s == null ? null : int.tryParse(s);
}
