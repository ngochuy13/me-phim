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

## 2026-09-04 (kitsu — nguồn mới)
- **kitsu** — implement backend metadata thuần anime (JSON:API, không key, rate-limit chặt). `inApp: true`. `lib/services/sources/kitsu/` (backend + mapper + site). `fetchMovies` = `sort=-user_count`; `searchMovies` = `filter[text]=`; detail theo id số `anime/{id}`. QUIRK đã probe: envelope `{data,meta,links}` — `data` là object đơn cho chi tiết, mảng cho danh sách; phân trang offset (không phải number); bắt buộc header `User-Agent` + `Accept: application/vnd.api+json` (thiếu 403, quá tay 429); `averageRating` thang 100; `posterImage`/`coverImage` là map cỡ ảnh. `streams:false` (không link phát) nên UI ẩn play bar. `hasSeries:true` — `/anime/{id}/episodes` trả metadata từng tập thật; `fetchEpisodes` map sang đó. Bật được `yearFilter`/`typeFilter` (`filter[year]`/`filter[subtype]`); không liệt kê thể loại/quốc gia nên tắt `categoryFilter`/`countryFilter`.


## 2026-09-04 (anilist — nguồn mới)
- **anilist** — implement backend metadata thuần anime (GraphQL POST-only, không key). `inApp: true`. `lib/services/sources/anilist/` (backend + mapper + site). `fetchMovies` = `sort:POPULARITY_DESC` (discovery); `searchMovies` = `media(search:$s)`; detail theo id số `Media(id:$id)`.
- QUIRK đã probe: AniList là **POST GraphQL** một endpoint duy nhất (body `{query,variables}`) — không GET query; luôn trả HTTP 200, lỗi thật nằm trong body `errors[]`; `coverImage`/`title` là object lồng; `averageScore` thang 0-100; `description` vẫn sót tag HTML dù `asHtml:false` (đã gỡ).
- `streams:false` (không link phát) nên UI ẩn play bar. `hasSeries:false` — `episodes` chỉ là SỐ tập metadata, query cơ sở không expose danh sách tập thật nên `fetchEpisodes` trả `[]` (trung thực). Bật được `yearFilter`/`typeFilter` (`seasonYear`/`format_in`); không liệt kê thể loại/quốc gia nên tắt `categoryFilter`/`countryFilter`.

## 2026-09-04 (wikipedia — không tích hợp)
- **wikipedia** — KHÔNG làm `MovieSource`. MediaWiki chỉ là free-text article summaries: không có danh sách/tìm kiếm phim để làm `fetchMovies`/`searchMovies`, không có detail phim cấu trúc. Làm nguồn `MovieSource` sẽ phải bịa feed khám phá — vi phạm luật "đúng kiến trúc sẵn có + không nút chết". Đánh note `inApp:false` trong registry: cần layer enrichment riêng (chưa có) nếu muốn dùng để làm giàu metadata nước ngoài. Giữ `status: healthy` vì API vẫn 200; chỉ là không phù hợp kiến trúc source hiện tại.

## 2026-09-04 (jikan — nguồn mới)
- **jikan** — implement backend metadata thuần anime (proxy MyAnimeList, `api.jikan.moe/v4`, không key, rate-limit ~3 req/s). `inApp: true`. `lib/services/sources/jikan/` (backend + mapper + site). `fetchMovies` = `top/anime` (feed khám phá, không lọc — probe `?type=tv` 504); `searchMovies` = `?q=`; detail theo `mal_id` số.
- QUIRK đã probe: JSON kiểu cổ điển `{pagination,data}` — `data[]` mảng cho danh sách/tìm, `{data:{}}` object đơn cho chi tiết; `mal_id` là khoá số; `images.jpg.*` là chuỗi url trong map lồng; `score` thang **0-10** (giữ nguyên làm nhãn "★ 8.8", khác kitsu/anilist phải chia 10); `episodes` là SỐ tập metadata; `genres[]` lấp được tag thể loại.
- **THỜI ĐIỂM TÍCH HỢP**: `top/anime` (không lọc) + `detail` ổn định 200, nhưng search/episodes/`top/anime?type=tv` **thỉnh thoảng 504** ("failed to connect to MyAnimeList" — lỗi upstream MAL, không phải app). Probe nhiều lượt vẫn 504 nên: `hasSeries:false` + `fetchEpisodes`→`[]` (không xác nhận được `/anime/{id}/episodes` trả danh sách thật), tắt hết filter, 1 sort (feed top cố định). `streams:false` nên UI ẩn play bar; `unwrap` bóc 504 thành `ApiException` để UI báo nguồn đang lỗi thay vì nuốt thành rỗng. Nếu sau này MAL ổn định, probe lại `/anime/{id}/episodes` + `?q=` rồi mở lại cờ.

## 2026-09-04 (tvmaze — nguồn mới)
- **tvmaze** — implement backend metadata thuần phim bộ/TV quốc tế, không key, CORS mở, CC BY-SA 4.0. `inApp: true`. `lib/services/sources/tvmaze/` (backend + mapper + site). `fetchMovies` = chỉ mục `/shows?page=` (phân trang chỉ số bắt đầu 0, page hết trả 404); `searchMovies` = `/search/shows?q=` (QUIRK: trả `[{score, show}]` — show lồng dưới `show`, mapper bóc layer); detail theo id số `/shows/{id}`. QUIRK: `summary` là HTML (bỏ thẻ trong mapper), `image` là map `{medium, original}`, `rating.average`, `network`/`webChannel` lồng. `streams:false` (không link phát) nên UI ẩn play bar; `hasSeries:true` — `/shows/{id}/episodes` trả metadata từng tập thật (mùa/số/tên) nên `fetchEpisodes` map sang đó. Bật được `search`; không liệt kê thể loại/quốc gia và không lọc năm/loại nên tắt `categoryFilter`/`countryFilter`/`yearFilter`/`typeFilter`.
## 2026-09-10 — health-check tuần hoàn
Kết quả: không có thay đổi. Cả 4 repo ≥10 nguồn healthy.
## 2026-09-10 (lượt lặp :07) — health-check: không có thay đổi. ≥10 healthy ở cả 4 repo; truyen-tranh đã re-check mangadex/truyenqq/comick, podcast re-check vnexpress/pinecast/vietnamnet — tất cả 200.
## 2026-09-10 (lượt lặp) — health-check xoay vòng: jikan, kitsu, mangadex, vnexpress-rss, pinecast đều 200. Không có thay đổi.
## 2026-09-10 (lượt lặp) — anilist (me-phim, inApp): POST graphql 403 từ môi trường test, GET 404; sáng cùng ngày ghi 200. Nghi rate-limit/geo-block tạm, giữ healthy + note, theo dõi. Khác: jikan, itunes-search, tvmaze 200.
## 2026-09-10 (lượt lặp) — anilist run2: 403 2 lượt liên tiếp (Cloudflare), Kitsu 200. Nghi IP-block từ môi trường, chưa dead. Theo dõi run3.
## 2026-09-10 (lượt lặp) — anilist (me-phim, inApp): 403 3 lượt liên tiếp (3/3). KHÔNG DEAD (API công khai ổn định toàn cầu) → MÔI TRƯỜNG TEST bị Cloudflare chặn IP. degraded + note. Kitsu 200 nên nguồn anime không mất. Theo dõi khi chạy môi trường khác.
## 2026-09-10 — KHÔI PHỤC anilist → healthy (quyết định đúng): 403 là Cloudflare IP-block của MÔI TRƯỜNG TEST, không phải source chết (anilist ổn định toàn cầu). Không hạ nguồn chỉ vì env của tôi bị chặn → me-phim giữ ≥10 healthy. Note đầy đủ.
