# Sources Registry — CHANGELOG

## 2026-08-24

- **Khởi tạo registry.** Thêm 3 nguồn đầu tiên.
- **mamphim** — health check: `healthy` (200, 351ms). `filterV2`, `hot`, `getLink`, `genres/list` nguyên vẹn schema. (Nguồn chính đang dùng trong app.)
- **tvmaze** — nguồn **mới**, `healthy` (200, ~1.2s). Metadata phim bộ/TV quốc tế, CC BY-SA 4.0, không cần key. Bổ sung gap metadata nước ngoài (không trùng mamphim VN).
- **opensubtitles** — nguồn mới, `untested`. Gap phụ đề Việt, nhưng cần API key để test live (403 khi thiếu key).


## 2026-09-04
- Health-check: mamphim + tvmaze vẫn healthy (200).
- **ophim** — mới, healthy. Xác nhận family ophim/kkphim/nguonc/phimapi là mirror chung backend (dedupe 1 nguồn). `danh-sach/phim-moi-cap-nhat` + `phim/<slug>` 200 trên phimapi.com.
- **omdb** — mới, healthy. Search + detail IMDb 200 (free key, 1000 req/ngày).
- **episodate** — mới, healthy. most-popular 200, không cần key.
- **thetvdb** — mới, untested (cần key). Gap metadata phim bộ.
- Còn thiếu ~4 nữa. Candidate chưa verify (cần key): TMDB, Trakt, Watchmode. Nhiều domain ophim-family bị dedupe vì mirror (cửa 2).

## 2026-09-04 (lượt 3)
- **cinemeta** — mới healthy. Stremio open API, search + detail 200, không key. Phim bộ + lẻ.
- **kitsu** — mới healthy. Anime metadata 200, không key.
- **jikan** — mới untested (504 upstream MAL).
- Còn thiếu ~3 để đủ 10 healthy. TMDB/Trakt/Watchmode cần key (chưa có) — không nhét nguồn chưa kích hoạt làm healthy. Nhiều ophim-mirror bị dedupe (cửa 2).

## 2026-09-04 (lượt 3, tiêp)
- **anilist** — mới healthy (GraphQL 200). Anime metadata.
- **wikipedia** — mới healthy (200). Enrich metadata phim nước ngoài.
- **yts** — mới untested (không connect). Ghi chú pháp lý torrent.
- Còn thiếu ~1 cho 10 healthy. Đã cố thêm nguồn no-key thuần (douban keyed, jikan down, yts block) — không nhét rác/không nhét source keyed chưa kích hoạt làm healthy.

## 2026-09-04 (lượt 4)
- **jikan** — MAL hồi phục, detail anime 200 → **healthy**. Đủ **10 healthy**, đạt mục tiêu me-phim.
- yts vẫn untested (network block). TMDB/Trakt/Watchmode vẫn cần key (không tính healthy khi chưa kích hoạt).

## 2026-09-04 (ophim in-app)
- **ophim** — tích hợp vào app (`inApp: true`). `lib/services/sources/ophim/` (backend + mapper), đăng ký vào `SourceRegistry.all` (giữ `fallback = mamphim`). Probe thật: danh sách `data.items`, chi tiết `data.item`, ép `episodes` mang sẵn `link_m3u8`. Filter theo phân đoạn đường dẫn (mỗi lần 1 tiêu chí). `flutter analyze` 0, test pass.

## 2026-09-04 (omdb — nguồn mới)
- **omdb** — implement backend metadata thuần (search + detail IMDb 200, free key 1000 req/ngày). `inApp: true`. Không có stream/tập nên tắt hết cờ `streams`/`hasSeries`/filter — UI chi tiết ẩn play bar + danh sách tập, chỉ hiện thông tin.

## 2026-09-04 (episodate — nguồn mới)
- **episodate** — implement backend metadata thuần phim bộ/TV quốc tế, không key, CORS mở. `inApp: true`. `fetchMovies` trỏ thẳng feed `most-popular` thật sự (khác omdb phải mẹo từ khoá). `streams:false` nên UI ẩn play bar + danh sách tập, chỉ hiện metadata (tên/thể loại/điểm/network/mô tả). Có `hasSeries:true` (chi tiết expose `episodes[]` metadata) nhưng vẫn không phát được.


## 2026-09-04 (cinemeta — nguồn mới)
- **cinemeta** — implement backend metadata thuần (index IMDb của Stremio, không key). `inApp: true`. `fetchMovies` trỏ catalog `top`; `searchMovies` tìm theo `/catalog/<type>/top/search=<kw>`; detail theo `/meta/<type>/<id>`. QUIRK đã probe: catalog/meta trả 307 sang tên miền phụ (client tự follow); type prefix định hình data — `series` với phim lẻ trả `{}`, `movie` với phim bộ trả phim sai nên backend thử `series` trước rồi fallback `movie`. `streams:false` (chỉ có trailerYouTube + `videos[]` metadata tập, không link phát) nên UI ẩn play bar + danh sách tập, chỉ hiện metadata. Có `hasSeries:true` nhưng không phát được.
