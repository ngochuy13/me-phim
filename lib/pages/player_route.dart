import 'package:flutter/material.dart';

import '../models/episode.dart';
import '../models/movie.dart';
import '../services/movie_api.dart';
import '../services/prefs.dart';
import 'player_page.dart';
import 'youtube_player_page.dart';

/// Lối mở màn phát duy nhất: chọn màn theo [Playback] của nguồn, để nơi gọi
/// (trang chi tiết, "Xem tiếp") không phải tự biết nguồn nào phát bằng gì.
Route<void> playerRoute({
  required MovieApi api,
  required Prefs prefs,
  required Movie movie,
  required Episode episode,
  List<Episode> episodes = const [],
  bool startFromBeginning = false,
}) => MaterialPageRoute(
  builder: (_) => switch (api.source.capabilities.playback) {
    Playback.youtube => YouTubePlayerPage(
      api: api,
      prefs: prefs,
      movie: movie,
      episode: episode,
      episodes: episodes,
      startFromBeginning: startFromBeginning,
    ),
    Playback.hls => PlayerPage(
      api: api,
      prefs: prefs,
      movie: movie,
      episode: episode,
      episodes: episodes,
      startFromBeginning: startFromBeginning,
    ),
  },
);
