# Prompt 4 — Build app core: Phim mới · Đang xem · Nguồn

> One-shot, chạy trên repo `me-phim` đang trống (mới `flutter create`).
> Đây là prompt build nền móng — làm đúng cái này thì thêm nguồn thứ 2, 3, 10 chỉ tốn 1 file + 1 dòng.

---

# Goal
Dựng app xem phim `me-phim` với **3 màn chính**: Phim mới · Đang xem · Nguồn.
Nguồn đầu tiên: **https://mamphim.space**.

Kiến trúc bắt buộc **port từ project tham khảo** `/Users/macbook/WorkPlace/Hackathon/me-truyen-chu` — đó là app đọc truyện đa nguồn đã chạy thật với ~38 nguồn. Cùng bài toán, chỉ khác domain: truyện→phim, chương→tập.

---

# Phase 0 — Recon (BẮT BUỘC, không được bỏ)

## 0.1 Đọc code tham khảo
Đọc **thật** những file này ở `/Users/macbook/WorkPlace/Hackathon/me-truyen-chu`, hiểu ý đồ thiết kế rồi mới viết dòng code nào:

| File | Học cái gì |
|---|---|
| `lib/services/novel_backend.dart` | Contract chung của 1 nguồn — gom đúng thứ các màn cần, không hơn |
| `lib/services/source/novel_source.dart` | Descriptor **const** của nguồn (id/label/host/description/capabilities/build) — UI đọc được metadata mọi nguồn mà không phải khởi tạo client |
| `lib/services/source/source_capabilities.dart` | Cờ khả năng tập trung, thay vì rải `supportsX` khắp widget |
| `lib/services/source/source_registry.dart` | Danh bạ nguồn + `byId()` + `fallback` |
| `lib/services/source/source_mapper.dart` | Dịch JSON thô của từng nguồn → model chung. **Model không biết nguồn nào tồn tại** |
| `lib/services/source/source_http.dart` | HTTP wrapper: retry, host dự phòng, cờ `healthy` |
| `lib/services/reading_progress.dart` | Lưu tiến độ theo `source.id`, prune LRU để SharedPreferences không phình |
| `lib/services/local_readings.dart` | Danh sách "đang đọc" cục bộ |

**Nguyên tắc cốt lõi phải giữ nguyên**: thêm nguồn mới = viết `<ten>_backend.dart` + `<ten>_mapper.dart`, khai 1 const source, thêm **đúng 1 dòng** vào registry. Không đụng `models/`, không đụng `pages/`.

Copy **thiết kế**, không copy mù code. Cái gì chỉ đúng cho truyện (offset scroll pixel, layout signature, EPUB) thì bỏ.

## 0.2 Recon nguồn mamphim.space
Đã biết trước: site chạy **Next.js App Router sau Cloudflare**, trả `text/html`, có header `vary: rsc, next-router-state-tree`. Nghĩa là **không có REST API public sẵn** — phải tự tìm.

Thứ tự thử:
1. Dò route JSON nội bộ: `/api/*`, `/_next/data/<buildId>/*.json`.
2. Dò RSC flight payload: gửi lại request kèm header `RSC: 1` xem trả gì.
3. Cuối cùng mới parse HTML.

Bắt buộc:
- Gửi `User-Agent` trình duyệt thật + `Accept-Language: vi`. Cloudflare chặn UA rỗng.
- Ghi lại **kết quả recon** vào `doc/sources/mamphim.md`: endpoint, param, response schema mẫu, cách phân trang, chỗ lấy link stream (m3u8 / embed / mp4).
- Recon xong **báo tao trước khi code mapper**. Nếu site chỉ render HTML thì nói rõ, đừng tự ý nhét thêm dependency parse HTML.
- Lịch sự: có delay giữa request, đừng bắn hàng trăm phát.

---

# Phase 1 — Khung xương (source-agnostic)

Viết trước, chưa dính mamphim:

```
lib/
├── models/            # thuần dữ liệu, KHÔNG import gì từ services/sources
│   ├── movie.dart          # id, slug, title, originTitle, poster, backdrop,
│   │                       # year, quality, lang, episodeTotal, episodeCurrent,
│   │                       # genres, country, description, updatedAt
│   ├── episode.dart        # id, name, index, serverName, streamUrl, embedUrl
│   ├── watching.dart       # movieId, episodeId, episodeIndex, positionMs,
│   │                       # durationMs, updatedAt, movie, source
│   └── category.dart
├── services/
│   ├── api_types.dart          # ApiException, MovieFilter, SortOption, StatusFilter
│   ├── movie_backend.dart      # abstract — contract 1 nguồn (xem 1.1)
│   ├── watch_progress.dart     # lưu vị trí xem, key theo source.id, prune LRU
│   ├── local_watching.dart     # danh sách "Đang xem" cục bộ
│   ├── prefs.dart
│   └── source/
│       ├── movie_source.dart
│       ├── source_capabilities.dart
│       ├── source_registry.dart
│       ├── source_mapper.dart
│       └── source_http.dart
├── theme/
└── pages/
```

## 1.1 `MovieBackend` — contract tối thiểu
Chỉ khai đúng những gì 3 màn cần, đừng phình:

```dart
abstract class MovieBackend {
  final ValueNotifier<bool> healthy = ValueNotifier(true);

  Future<List<Movie>> fetchMovies({required MovieFilter filter, int page = 1});
  Future<List<Movie>> searchMovies(String keyword, {int page = 1});
  Future<Movie> fetchMovieDetail(String id);
  Future<List<Episode>> fetchEpisodes(String movieId);
  Future<Episode> resolveStream(Episode episode); // lấy link phát thật
  Future<List<Category>> fetchCategories();
  void dispose();
}
```

Không có tài khoản/đăng nhập/sync server ở bản này — "Đang xem" lưu **cục bộ**. Nguồn nào sau này có sync thì bật cờ trong `SourceCapabilities`.

## 1.2 `SourceCapabilities`
Mặc định `true`, nguồn thiếu gì tắt cờ đó: `search`, `categoryFilter`, `countryFilter`, `yearFilter`, `sorts`, `hasSeries`, `subtitleVi`, `dubVi`.
UI đọc cờ để ẩn/hiện control → **nguồn mới không phải sửa widget nào**.

---

# Phase 2 — Nguồn mamphim

```
lib/services/sources/mamphim/
├── mamphim_backend.dart   # implements MovieBackend + const kMamphimSource
└── mamphim_mapper.dart    # extends SourceMapper
```

- `kMamphimSource`: `id: 'mamphim'` (**không bao giờ đổi** — đổi là user mất hết tiến độ xem), `label: 'MamPhim'`, `host: 'mamphim.space'`.
- Thêm đúng 1 dòng vào `SourceRegistry.all`, đặt làm `fallback`.
- Mọi field parse phải **null-safe**: site đổi schema thì app degrade, không crash.
- Không hardcode field JSON rải rác trong backend — gom hết vào mapper.

---

# Phase 3 — 3 màn hình

`BottomNavigationBar` 3 tab, giữ state khi chuyển tab (`IndexedStack`).

## Tab 1 — Phim mới
- Grid poster, `GridView.builder`, infinite scroll + pull-to-refresh.
- Poster dùng `cached_network_image`, có `memCacheWidth` theo kích thước hiển thị — **cấm** load ảnh full-size vào ô 120px.
- Card hiện: poster, tên, năm, badge chất lượng, badge "Tập X/Y".
- Filter chips (thể loại/quốc gia/năm) chỉ hiện khi `capabilities` cho phép.
- Đủ 4 trạng thái: skeleton shimmer → empty có CTA → error có nút thử lại → success.

## Tab 2 — Đang xem
- Đọc từ `local_watching`, sort theo `updatedAt` giảm dần.
- Mỗi item: poster, tên, "Tập 5", **progress bar** theo `positionMs/durationMs`, nút "Xem tiếp".
- Swipe để xoá + có undo.
- Nhóm theo nguồn khi có nhiều hơn 1 nguồn.
- Empty state: "Chưa xem phim nào" + nút nhảy sang tab Phim mới.

## Tab 3 — Nguồn
- List `SourceRegistry.all`: label, host, description, chip khả năng.
- Radio chọn nguồn đang dùng, lưu vào prefs, đổi nguồn → 2 tab kia reload.
- Badge sức khoẻ nguồn theo `backend.healthy`.
- Hiện tại mới có 1 nguồn — **màn vẫn phải viết cho đúng dạng list**, không hardcode 1 phần tử.

## Phụ trợ (cần để "Đang xem" có nghĩa)
Không có chỗ phát thì không sinh ra được tiến độ xem, nên làm mức tối thiểu:
- **Màn chi tiết**: backdrop, mô tả, danh sách tập theo server.
- **Màn player**: `video_player` + `chewie`, hoặc `webview_flutter` nếu nguồn chỉ có link embed.
- Lưu vị trí xem mỗi ~5s và lúc `dispose`, ghi qua `watch_progress`.
- Mở lại tập đang dở → seek đúng chỗ cũ, có nút "Phát từ đầu".

---

# Ràng buộc
- **Dependency**: được dùng `http`, `shared_preferences`, `cached_network_image`, `connectivity_plus`, `video_player`, `chewie`. Muốn thêm bất kỳ package nào ngoài danh sách này → **hỏi tao trước**.
- Không state management nặng (`bloc`/`riverpod`) nếu chưa hỏi. Bên tham khảo dùng `ValueNotifier` + `setState` là đủ.
- File > 200 dòng phải tách. Widget > 150 dòng phải tách.
- Comment tiếng Việt, giải thích **tại sao**, không phải mô tả lại code.
- Không `dynamic`, không `!` bừa. JSON đi qua helper `Json.text/integer/decimal/list`.
- Không commit. Làm xong tao tự review.
- Làm theo đúng thứ tự Phase, **xong phase nào báo phase đó**, đừng dồn hết cuối cùng mới nói.

# Gate trước khi báo done
1. `flutter analyze` → **0 issues**
2. `dart format --set-exit-if-changed lib test` → pass
3. `flutter run -d chrome` (hoặc simulator) mở được, 3 tab bấm qua lại không crash
4. Tự review diff theo checklist trên

# Output
- 3 tab chạy được với dữ liệu thật từ mamphim.space
- `doc/sources/mamphim.md` ghi kết quả recon API
- Report: đã làm gì, chỗ nào phải workaround và tại sao, giới hạn còn lại, 3 việc nên làm tiếp
