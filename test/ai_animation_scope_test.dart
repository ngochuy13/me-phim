import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:me_phim/services/movie_api.dart';
import 'package:me_phim/services/prefs.dart';
import 'package:me_phim/services/sources/maccms/maccms_backend.dart';
import 'package:me_phim/services/sources/youtube/youtube_backend.dart';

Future<Prefs> _prefs() async {
  SharedPreferences.setMockInitialValues({});
  return Prefs.load();
}

/// Nguồn hoạt hình AI có tab riêng: chúng **không** được lọt vào trang chủ /
/// tìm kiếm chung (hàng chục nghìn bộ tiếng Trung đè mất phim Vietsub), và tab
/// riêng phải theo đúng công tắc bật/tắt ở tab Nguồn.
void main() {
  test('trang chủ không gom nguồn AI, tab AI có đủ cả hai', () async {
    final p = await _prefs();

    expect(p.feedSources, isNot(contains(kLziAiSource)));
    expect(p.feedSources, isNot(contains(kBfzyAiSource)));
    expect(p.feedSources, contains(SourceRegistry.fallback));
    expect(p.feedSources, isNot(contains(kYouTubeAiSource)));
    expect(p.aiAnimationSources, [
      kYouTubeAiSource,
      kLziAiSource,
      kBfzyAiSource,
    ]);
  });

  test('tắt một nguồn AI ở tab Nguồn -> tab AI bớt đúng nguồn đó', () async {
    final p = await _prefs();
    await p.setSourceHidden(kBfzyAiSource.id, true);

    expect(p.aiAnimationSources, [kYouTubeAiSource, kLziAiSource]);
  });

  test('chọn nguồn AI làm nguồn chính thì trang chủ có phim của nó', () async {
    final p = await _prefs();
    await p.saveSource(kLziAiSource);

    expect(p.feedSources, contains(kLziAiSource));
    expect(p.feedSources, isNot(contains(kBfzyAiSource)));
  });
}
