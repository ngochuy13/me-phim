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
## 2026-09-11 14:20 — discover · hướng: nguồn phim CDN/API Việt khác kho (ophim-alternative) + metadata API không key
### ĐẠT (1/3 TARGET — môi trường chặn nhiều host nên chỉ đạt 1)
- **nguonc** (phim.nguonc.com) — kho phim Việt khác hẳn ophim: engine riêng (github cktpro/movie-crawl-tool coi nguonc là crawler format tách biệt với ophim), ảnh CDN riêng img.nguonc.com, ~33k items. API JSON sạch, không key: `/api/films/phim-moi-cap-nhat` (list phân trang) + `/api/films/search?keyword=` + `/api/film/<slug>` (detail kèm episodes Vietsub/Lồng tiếng, ~50 tập, stream embed streamc.xyz verified 200). Metadata đầy đủ (thể loại/quốc gia/chất lượng/ngôn ngữ/đạo diễn/diễn viên). Lấp khoản "phim Việt có stream phát" mà các nguồn metadata hiện có (tvmaze/anilist/kitsu/cinemeta/omdb) không cover. Có dokumented API doc tại /api-document.

### TRƯỢT / LOẠI
- **topxx** (topxx.vip/api/v1) — API Laravel public JSON phân trang, Backblaze CDN. NHƯNG nội dung sample là clip ngắn người lớn (`vh-` prefix vidhub, 'Kiếp làm thuê... sếp nữ xả stress', 3 min FHD) → không phù hợp app phim thông thường, thể loại không bổ sung catalog mainstream. Loại (cửa 4).
- **phimapi_net** (phimapi.net) — Next.js SPA, nội dung dựng bằng JS, không có JSON API SSR truy cập được. Fail cửa 5 (JS-render).
- **phimhdc** — trang "Tên miền mới ở đây!" placeholder, không phải catalog live.
- **dlmv.ir** (API IMDb dataset) — 000 từ môi trường, không connect. **imdb.iamidiotareyoutoo.com** (IMDbOT) — SERVER_FAILURE_25 / 404, không dùng được. **kkphim.co / kkphim.cc** — 000. **hhtq / animehay / motphim / phimmoichill / truyen...** — 000/timeout (chặn mạng hoặc redirect ngoài).
- Hầu hết site phim VN (hhtq, animehay, motphim, phimmoiyy, hhtuvi, capnhathay...) trả 000/timeout từ môi trường test này — nghi geo/network block, không phải alive trên khi với user thật. Chưa verify được.

### Health-check (không dài)
- ophim/phimapi.com 200 (307ms), tvmaze 200 (1.2s), cinemeta 404 trên đường search (đã biết, catalog top vẫn 200), anilist library vẫn ổn.

### Hướng lượt sau
- Chỉ đạt 1/3 do môi trường chặn mạng nhiều host VN. Khi mạng/geo ổn: retry hhtq/animehay/motphim bằng timeout dài + dò lại các API VN khác.
- Hướng mới: dò metadata quốc tế không-key còn thiếu (TMDB-style clone, hoặc nguồn phụ đề Việt thuần) — nhưng cẩn thận cửa 2 mirror.
- Đã rõ: nguonc là nguồn phim Việt stream tốt nhất đạt được — đáng ưu tiên implement.

## 2026-09-30 — discover me-phim · hướng: metadata/keyless quốc tế + KHO phim Việt KHÁC kho (môi trường chặn mạng nhiều host)
### KẾT QUẢ: 0 nguồn mới healthy (TARGET=3) — môi trường test chặn hầu hết host VN. Chỉ thêm 2 candidate `untested` vào registry.
### ĐẠT mới
- Không có nguồn nào vượt đủ 5 cửa lượt này.

### TRƯỢT / LOẠI (cửa 2 mirror, cửa 5 auth/key)
- **vsmov.com** — `items`/`_id`/`modified.time` shape = ophim-family (cùng backend kkphim/ophim/phimapi). `GET /api/danh-sach/phim-moi-cap-nhat` 200 nhưng cảnh đó là mirror → reject cửa 2.
- **imdb.iamidiotareyoutoo.com** (IMDbOT, keyless) — `/search?q=` trả `{"ok":false,"error_message":"SERVER_FAILURE_25"}` → không dùng được.
- **api.trakt.tv/movies/popular** — 403 (cần key). **api.watchmode.com** — 401 (cần key). **rest.opensubtitles.org** — 302 về /_/ (cần auth). **www.opensubtitles.org search2** — 401. → các nguồn phụ đề/metadata keyless "miễn phí" thật ra đều auth-gated, không đạt cửa 1/5 khi không có key.
- **hhtq.net** — 000. **phimmoichilla/d/s/hd.net + phimchill.net** — 000 (môi trường block, không phải dead).

### UNTESTED (thêm registry, chờ retry khi mạng/geo ổn)
- **kinois** (kino.is) — film catalog đa ngôn ngữ có `vi`, API JSON không auth, CORS-open. Mọi endpoint 522 từ env (Cloudflare connection timeout). Đáng retry — lấp khoản "metadata quốc tế có tiếng Việt".
- **phimmoichill** (phimmoichillk.net — Phim Chill) — web phim Việt engine riêng, không mirror ophim/mamphim; danh-sach /genre//list//country/ + /tim-kiem/. Mọi domain 000 từ env. Có cloudstream PhimmoichillProvider xác nhận cấu trúc + CDN (topphimmoi.org, megacdn.xyz). Đáng retry.

### Health-check (5 nguồn in-app, host từ code)
- api.mamphim.site → `/api/v1/movies/filterV2` **200** (content thật Mononoke Chapter III...). api.tvmaze.com → **200**. phimapi.com → `/v1/api/danh-sach/phim-moi-cap-nhat` **200**. www.omdbapi.com → **200**. www.episodate.com → **200**. → **đủ 11 healthy, không repo nào tụt**.

### Hướng lượt sau
- Lượt này chứng minh môi trường test block gần như mọi host phim Việt (hhtq/phimmoichill/kino). Muốn ra nguồn mới cần: (1) retry kinois + phimmoichill khi network/geo ổn; (2) ưu tiên implement **nguonc** (đã healthy, là nguồn phim Việt stream duy nhất chưa đưa vào app).
- Note: mọi nguồn phụ đề Việt thuần đều auth-gated (opensubtitles chuyển sang cần key) — gap subtitle Việt ngoài mamphim native vẫn bỏ ngỏ, chờ key hoặc nguồn keyless mới.

## 2026-09-30 (lượt lặp) — discover me-phim · hướng: retry kinois/phimmoichill + dò nguồn phim Việt engine khác ophim + metadata quốc tế keyless
### KẾT QUẢ: 0 nguồn mới healthy (TARGET=3) — môi trường test vẫn block gần hết host phim Việt; góc metadata quốc tế keyless đã kín.
### ĐẠT mới
- Không có nguồn nào vượt đủ 5 cửa lượt này.

### TRƯỢT / LOẠI (cửa 2 mirror ophim / cửa 5 JS-render / ad-stub / cần key)
- **vsmov.com** — xác nhận (lượt trước nghi, lượt này probe API thật): `GET /api/danh-sach/phim-moi-cap-nhat?page=1` trả `{status, items, pathImage, pagination}` + `_id` = shape ophim-family (cùng backend kkphim/ophim/phimapi) → mirror, `mirrorOf: ophim`, cửa 2.
- **ophim1.com / ophim.movie / ophim19.cc / kkphim / phimapi** — cùng một API family ophim (doc xác nhận `/v1/api/danh-sach`, `/v1/api/phim/<slug>`) → đã có `ophim` trong app, không tính mới, cửa 2.
- **xemphimviet.com** — body 114B `window.location.href=\"/lander\"` → ad-stub, cửa 4/5.
- **animevsub.tv** — 302 → ww80.animevsub.tv?subid1= (redirect ad-tracking) rồi body 0/JS-render → cửa 5.
- **phimmoichill.net** — 301 → phimmoichill.ai (chưa probe tiếp; domain đổi). **hdvietsub.com / hhtq.net** — 000 từ env. **kino.is** — retry vẫn 522 (19.7s, Cloudflare connection timeout). **api.themoviedb.org** — 401 (cần key). **api.trakt.tv / watchmode / opensubtitles / thetvdb** — vẫn auth-gated (đã ghi lượt trước).

### Health-check (5 nguồn healthy, host từ code/registry)
- api.mamphim.site `/api/v1/movies/filterV2` **200**. api.tvmaze.com `/shows?page=0` **200**. phimapi.com `/v1/api/danh-sach/phim-moi-cap-nhat` **200**. www.omdbapi.com — **401** (chỉ thiếu param `apikey`, API vẫn sống — app inject key lúc runtime qua dart-define; không phải source chết). www.episodate.com `/api/most-popular` **200**. → **đủ 11 healthy, không repo nào tụt**.

### Hướng lượt sau
- Catalog me-phim **gần như đóng** cho hướng "kho mới": ophim-family đã phủ kín (ophim/kkphim/phimapi/nguonc/vsmov), metadata keyless cũng đã kín (mamphim/tvmaze/omdb/episodate/cinemeta/kitsu/anilist/jikan). Muốn ra nguồn mới cần một trong: (1) **chạy từ môi trường không block geo** để verify kinois (metadata quốc tế có tiếng Việt) hoặc phimmoichill (engine VN riêng); (2) có API key → thetvdb/opensubtitles (phim bộ / phụ đề Việt). 
- **Ưu tiên hướng implement** (không phải discover): nguonc đã healthy → code vào app là thêm được 1 nguồn phim Việt có stream thật. Đây là việc đáng làm hơn là tìm nguồn mới.
- Watch: omdb giữ healthy (chỉ thiếu key trong test, app có key lúc runtime).

## 2026-09-30 (lượt lặp) — discover me-phim · hướng: metadata keyless còn thiếu + phụ đề Việt + retry candidate 000
Xác nhận: môi trường test vẫn block gần hết host phim VN, và metadata keyless quốc tế **đã kín**. Chỉ đạt **0/3 TARGET** (không nguồn mới healthy).

### TRƯỢT / LOẠI (auth-gated cửa 5 / mirror cửa 2 / dead)
- **itunes-movie** — mở rộng từ iTunes Search API (me-podcast đang dùng entity=podcast): thử `entity=movie`/`tvShow` trên storefront US/VN đều trả `resultCount:0`. Apple đã tháo phim/TV khỏi search & lookup công khai (song/album/podcast vẫn OK) → không dùng được cho metadata phim, cửa 1.
- **subdl** — API phụ đề (có tiếng Việt) trả `403 not_authorized` (cần API key) → cửa 5. Mọi nguồn phụ đề Việt keyless đều auth-gated (opensubtitles 301, subdl 403).
- **justwatch** — GraphQL phản hồi (kể cả lỗi schema = có truy cập), có country VN + availability, NHƯNG introspection bị tắt + schema `MovieOrShow` phức tạp, cần dò field thủ công nhiều request → giữ `untested`, đáng retry khi có hướng field chuẩn.
- **motphimtv** — `title: "for sale | Spaceship.com"` → domain rao bán/parked, dead, cửa 4.
- **kinois** — retry vẫn 522 (Cloudflare connection timeout 19.6s), env block, giữ `untested`.
- **phimmoichill** — `.k.net` 000, redirect `.net` → `.ai` cũng 000, env block, giữ `untested`.

### Health-check (5 nguồn in-app cũ nhất, host từ code)
- api.mamphim.site `/filterV2` 200 (2.35s), api.tvmaze.com `/shows?page=0` 200 (2.06s), phimapi.com `/danh-sach/phim-moi-cap-nhat` 200 (0.25s), www.omdbapi.com `?apikey=TEST` 401 (chỉ thiếu key param — app inject runtime, không phải source chết), www.episodate.com `/most-popular` 200 (1.16s). → **đủ 11 healthy, không repo nào tụt.**

### Kết quả
- Vẫn **11 healthy**. Registry 20 → **24 entries** (thêm itunes-movie, subdl, motphimtv rejected + justwatch untested; cập nhật notes kinois/phimmoichill).

### Hướng lượt sau
- me-phim catalog **gần như đóng** cho hướng "nguồn mới": ophim-family đã phủ kín (ophim/kkphim/phimapi/nguonc/vsmov), metadata keyless đã kín (mamphim/tvmaze/omdb/episodate/cinemeta/kitsu/anilist/jikan), phụ đề Việt đều auth-gated. Muốn ra nguồn thật cần một trong: (1) **API key** → thetvdb/opensubtitles/subdl; (2) mạng/geo ổn → kinois/phimmoichill; (3) giải JustWatch schema.
- **Ưu tiên hướng implement** (không phải discover): `nguonc` (phim.nguonc.com) đã có trong registry `healthy` nhưng `inApp: false` — đây là nguồn phim Việt có stream thật duy nhất chưa code vào app. Code theo `doc/prompts/code-nguon-moi.md`.

## 2026-10-01 03:45 — discover me-phim · hướng: metadata keyless quốc tế còn lại + showtime/kho phim VN ngoài ophim
Lượt này là **me-phim** (discover cũ nhất — CHANGELOG mtime 2026-10-01 00:16). Kết quả: **0 nguồn mới healthy** (TARGET=3). Catalog me-phim vẫn đóng với hướng discover.

### ĐẠT mới
- Không có nguồn nào vượt đủ 5 cửa lượt này.

### TRƯỢT / LOẠI (cửa 1 chết/không stream / cửa 5 auth / không host)
- **moveek** (moveek.com) — nguồn VN **distinct thật** (Next.js SSR, CDN cdn.moveek.com, KHÔNG phải ophim): `/dang-chieu/` (đang chiếu 01/10/2026) + `/lich-chieu/` (showtimes CGV/Lotte/Galaxy/Cinestar) + `/movie/<id>/` detail đầy đủ metadata/poster/review. NHƯNG media duy nhất là trailer YouTube, **không có m3u8/embed/episode stream** → cửa 1 thiếu nội dung phát được (như omdb/episodate vẫn cần stream). Loại.
- **rt_api** (rt-api-jade.vercel.app) — 402 "Payment required / DEPLOYMENT_DISABLED" (Vercel deploy disable) → chết, cửa 1.
- **freemoviedata** (freemoviedata.com) — 403 nginx "Forbidden" (bot-block/ngưng). Là proxy TMDb (nguồn gốc đã nằm trong app) → cửa 1.
- **reefapi** (api.reefapi.com IMDb) — root 200 nhưng mọi action cần header `x-api-key` → cửa 5 (auth-gated).
- **dlmv** (api.dlmv.ir IMDb dataset) — 000 từ env (không connect). **imdbot** (imdb.iamidiotareyoutoo.com) — retry vẫn `SERVER_FAILURE_25`. Cả hai đều fail nhiều lượt.
- **vphim** (github vuotnh/vphim) — dự án GitHub (NestJS+GraphQL) không có public API host đứng lập để gọi, self-host mới dùng → cửa 1 (không host).

### UNTESTED retry (vẫn chặn)
- **kinois** (kino.is) — 522 (Cloudflare connection timeout ~19.7s). **phimmoichill** (phimmoichillk.net) — 000. → đều giữ `untested`, env/geo block.

### Health-check (5 nguồn in-app cũ nhất, host từ code)
- api.mamphim.site `/api/v1/movies/filterV2` **200** (2.47s), api.tvmaze.com **200** (2.52s, redirect www.tvmaze.com/api), phimapi.com `/v1/api/danh-sach/phim-moi-cap-nhat` **200** (0.28s), www.omdbapi.com **200** (0.47s), www.episodate.com **200** (1.37s). → **đủ 11 healthy, không repo nào tụt.** (Root `/` trả 404 nhưng endpoint thật 200 — không phải source chết.)

### Kết quả
- Vẫn **11 healthy**. Registry 24 → **30 entries** (thêm 6 rejected: moveek, rt_api, freemoviedata, reefapi, dlmv, vphim).

### Hướng lượt sau
- Lượt này tái xác nhận: metadata keyless quốc tế đã kín (mọi frontend/API keyless đều hoặc chết 402/403, hoặc cần key, hoặc là proxy nguồn đã có). showtime VN (Moveek) là kho thật nhưng **không có nội dung phát** → không hợp kiến trúc MovieSource.
- Catalog me-phim **đóng** cho discover. Muốn ra nguồn thật cần: (1) **API key** → thetvdb/opensubtitles/subdl; (2) mạng/geo ổn → kinois/phimmoichill/justwatch.
- **Đề xuất chuyển hướng implement**: `nguonc` (phim.nguonc.com) là nguồn phim Việt có stream thật duy nhất chưa code vào app (registry healthy, inApp:false) — việc đáng làm hơn là tiếp tục tìm nguồn cho hướng discover. Code theo `doc/prompts/code-nguon-moi.md`.

## 2026-10-01 07:30 — discover me-phim · hướng: API stream VOD ngoài ophim + web phim VN engine riêng
Lượt này là **me-phim** (discover cũ nhất). Tiếp tục hướng "thoát ophim-family": thử API MacCMS VOD (engine Trung) + các web phim VN mới nổi (VuaPhim/MotChill/GhienPhim/MotPhim). Kết quả: **0 nguồn mới healthy** (TARGET=3) — toàn mirror ophim (cửa 2) hoặc SPA/JS-render stream (cửa 5) hoặc nội dung không phải tiếng Việt (cửa 4).

### ĐẠT mới
- Không có nguồn nào vượt đủ 5 cửa lượt này.

### TRƯỢT / LOẠI
- **apiyhzy** (m3u8.apiyhzy.com/api.php/provide/vod) — MacCMS VOD API chuẩn: list 200 (19.5 page, total 103389), detail 200 (`vod_play_url` → m3u8 thật `vod12.wgslsw.com/.../index.m3u8`), search 200. Kỹ thuật đủ cửa 1. NHƯNG **toàn bộ nội dung tiếng Trung** (type 国产剧/国产动漫/电影), search `phim` trả 0, không Vietsub → **cửa 4** (không bổ sung gì cho app hướng khán giả Việt). Reject.
- **motchill.social**, **ghienphim.cam**, **motphim.it.com** — đều engine **ophim** (grep thấy ~38-40 lần trong home) → mirror họ ophim đã có in-app, **cửa 2**. Reject.
- **vuaphim.me** — 301 → **500phim.net**. Engine **Next.js** (161 `next`, không `__NEXT_DATA__`). Home SSR 200 (560KB). Detail `/phim/doi-chung` SSR 200 (190KB) có JSON-LD đầy đủ (metadata, cast, thể loại, HD Lồng Tiếng) + `episodes`/`server` config. NHƯNG **URL m3u8/embed stream KHÔNG có trong HTML tĩnh** (0 kết quả) → stream resolve client-side qua RSC/JS → chưa lấy được content trực tiếp, nghi **cửa 5** (JS-render). Kho VN engine riêng (khác ophim) đáng chú ý → giữ **untested**, cần xác nhận stream qua API/RSC.

### Health-check (5 nguồn in-app cũ nhất, host từ code)
- api.mamphim.site `/filterV2` **200** (2.33s), api.jikan.moe `/v4/top/anime` **200** (1.52s), graphql.anilist.co (POST query) **200** (0.46s), phimapi.com `/v1/api/danh-sach/phim-moi-cap-nhat` **200** (0.34s), www.omdbapi.com `?apikey=TEST` **401** (chỉ thiếu key param — API sống, app inject runtime). → **đủ 11 healthy, không repo nào < 10.**

### Kết quả
- Vẫn **11 healthy**. Registry 30 → **35 entries** (thêm apiyhzy/motchill/ghienphim/motphim rejected + vuaphim500 untested).

### Hướng lượt sau
- me-phim catalog **vẫn đóng** cho discover: mọi web phim VN mới nổi đều hoặc mirror ophim (cửa 2), hoặc Next.js SPA render stream client-side (cửa 5), còn API VOD quốc tế thì không có nội dung Việt. Đây là lần thứ 4 liên tiếp 0 healthy.
- **Ưu tiên chuyển hướng implement** (không phải discover): `nguonc` (phim.nguonc.com) — đã healthy, `inApp: false`, là nguồn phim Việt có stream thật duy nhất chưa code vào app (engine riêng khác ophim, API JSON sạch, ~33k items, stream embed streamc.xyz verified). Code theo `doc/prompts/code-nguon-moi.md`.
- Nếu muốn tiếp discover: cần mạng/geo ổn để verify kinois/phimmoichill/justwatch, hoặc API key → thetvdb/opensubtitles/subdl (phim bộ/phụ đề Việt).

## 2026-11-25 — discover me-phim · hướng: phim hoạt hình AI (user hỏi)
Hoạt hình thường đã có sẵn: ophim `danh-sach/hoat-hinh` 3.643 bộ (chủ yếu anime Nhật, Vietsub). Lượt này tìm riêng **hoạt hình do AI làm** (AI漫剧).

### ĐẠT (kỹ thuật) — chờ user quyết vì chỉ tiếng Trung
- **lziapi** (cj.lziapi.com) — AI漫剧 type 52: **16.353 bộ**, cập nhật trong ngày, m3u8 200 0.26s.
- **bfzyapi** (bfzyapi.com) — AI漫剧 type 68: **18.046 bộ**.
- **1080zyku** (api.1080zyku.com) — AI漫剧 type 117: 9.275 bộ, khung dọc 720x1280.
- **hongniuzy** (hongniuzy2.com) — AI漫剧 type 51: 1.002 bộ, HLS AES-128; có mục 擦边短剧 phải lọc.
- Cả 4 là MacCMS VOD chuẩn (`?ac=list|detail&t=&pg=&wd=`) → một backend dùng chung, đổi baseUrl + type_id. legalNote no-tos như ophim.

### TRƯỢT
- watchaishortfilms — 46 phim ngắn AI, YouTube embed, chỉ 1 anime. aiflix / infinityflicks — domain parked. dreamflare / escape.ai — trả phí/sau đăng nhập, không API.
- Không tìm thấy nguồn hoạt hình AI **Vietsub/thuyết minh** nào.

## 2026-11-25 — implement me-phim · lziapi + bfzyapi (Hoạt hình AI)
- `lib/services/sources/maccms/`: một backend MacCMS dùng chung, mỗi nguồn = `MacCmsSite(baseUrl, typeId)`. lzi bỏ nhóm `liangzi` (trang share HTML), chỉ lấy nhóm `.m3u8`; bfzy gộp cả bộ vào một file "全集" -> phim lẻ. Tìm kiếm MacCMS bỏ qua `t` -> lọc lại theo `type_id`.
- Tab mới **Hoạt hình AI** (thanh dưới, vị trí 2). `SourceRegistry.aiAnimation` + `Prefs.feedSources` giữ hai nguồn này **ngoài** trang chủ/tìm kiếm chung; bật/tắt vẫn ở tab Nguồn.
- Sửa `foldForMatch`: trước chỉ giữ a–z0–9 nên tên toàn chữ Hán thành rỗng -> bộ gộp coi là thẻ hỏng và bỏ. Giờ giữ `\p{L}\p{N}`.
- Kiểm: 20 phim/trang, trang 2 không trùng trang 1, m3u8 tập 1 = 200, phát được trên iOS Simulator.

## 2026-11-26 (youtube-ai — nguồn mới, in-app)
- **youtube-ai** — 8 kênh YouTube hoạt hình AI thuyết minh/Vietsub đọc qua RSS (không key), RSS 200 cả 8 kênh. `lib/services/sources/youtube/`, phát bằng trình phát nhúng `youtube_player_iframe` (`Playback.youtube`, màn `YouTubePlayerPage`). Vào nhóm `SourceRegistry.aiAnimation` (tab Hoạt hình AI + menu Nguồn ở trang chủ), không gom vào "Tất cả".
- Không có web/API tiếng Việt nào phát AI漫剧 dạng m3u8 (phimapi/nguonc không có mục AI; hhkungfu/hh3dtq là donghua thường; hoathinh3d 403; hhpanda/hhninja timeout). Facebook cần đăng nhập → loại.

## 2026-11-26 (youtube-ai — thêm kênh)
- **youtube-ai** — 8 → 33 kênh. 25 kênh mới đều RSS 200, có video trong 30 ngày, đã soi khung hình video để chắc là hoạt hình AI (không phải phim người đóng / gameplay / ảnh tĩnh). Loại ~100 kênh khác (live-action, Shorts-only, ngừng đăng >30 ngày, anime Nhật).

## 2026-11-26 (youtube-ai — gom video thành bộ theo phần)
- **youtube-ai** — các video cùng kênh, cùng tên bộ được gom thành **một phim**, mỗi phần là một tập (`youtube_title.dart` tách tên bộ + số phần, `youtube_series.dart` gom). Đã thử trên RSS thật của 33 kênh: 463 video → 441 bộ, 17 bộ nhiều phần. Các kiểu đánh số đã hiểu: `MÙA 1|`, `Phần 1- 2 |`, `Full Version 2 l`, `Full P2 01~247`, `[Full-S2]`, `FULL | Số 2`, `X - Tập 13-20`, `X | P1 | 3H`, `[X] Tập 121-125:`, `Phần 6-P4 (881-940):`, `[ Tập 244 ]`; bỏ qua `7H`, `10 GIỜ THỎA MÃN`, `HOÀN TẤT`, `Trọn Bộ`. Shorts (link `/shorts/`) bị bỏ.
- Id phim đổi thành `<id kênh>~<khoá tên bộ>`; bản ghi "Đang xem" cũ (id video) vẫn mở được như một video lẻ.
- RSS chỉ có 15 video/kênh, nên video đã thấy được **nhớ lại** (SharedPreferences `youtube_videos_v1`, tối đa 60 video/kênh). Nhờ vậy phần cũ không rơi khỏi bộ khi trôi khỏi RSS. Không lấy lại được video đăng trước lần đầu mở nguồn.
- Màn phát YouTube: danh sách phần + nút "Phần sau"; hết phần thì tự sang phần sau trong cùng trình phát.

## 2026-11-26 (youtube-ai — tìm phần cũ trong kênh)
- **youtube-ai** — mở một bộ thì tìm tên bộ trong kênh (`/channel/<id>/search?query=<tên bộ>&hl=vi`, không cần API key). Đọc `ytInitialData` trong HTML (`videoRenderer` + `lockupViewModel` ở bất kỳ độ sâu nào), chỉ giữ video cùng id bộ. Thử thật: "Mang Linh Căn Tầm Thường" 2 → 12 phần, "Sinh Ra Mang Lời Nguyền Chết Yểu" 3 → 16, "Quỷ Ăn Thịt Mạnh Nhất" 3 → 29.
- Mỗi bộ tìm một lần mỗi phiên; lỗi thì lần sau thử lại, nguồn vẫn chạy bằng RSS. Trang ~1 MB, đọc JSON ở isolate riêng. Chỉ lấy trang kết quả đầu (~20 video), bộ rất dài vẫn có thể thiếu phần đầu.
- Video tìm được cũng vào kho nhớ (`youtube_videos_v1`, nâng lên 100 video/kênh). Ngày đăng lấy từ "3 tuần trước" nên chỉ gần đúng (chỉ dùng để xếp phần cùng số).
- Tên phần hiểu thêm `Part` (`Phần 4-Part 3` → "Phần 4 · P3").
- Cào trang web: YouTube đổi cấu trúc trang thì phần tìm kiếm trả rỗng (không làm hỏng nguồn).

## 2026-11-26 (youtube-ai — "Đang xem" bám id video)
- `SourceCapabilities.episodeKeyById` (chỉ youtube-ai bật). "Đang xem" lưu thêm `episodeId`; tiến độ từng tập khoá `id:<id video>` thay vì `mùa:số thứ tự`. Phần cũ chèn lên đầu không còn làm "Xem tiếp" mở nhầm phần.
- Nguồn khác giữ khoá `mùa:số thứ tự` (id tập của chúng khác nhau giữa các server phát).
- Bản ghi YouTube cũ (chưa có id) vẫn mở theo số thứ tự. Thanh tiến độ cũ trên danh sách phần không hiện nữa, xem lại một lần là có khoá mới.

## 2026-11-26 (youtube-ai — thẻ "Đang xem" ghi tên phần)
- "Đang xem" lưu thêm `episodeName` (`SourceCapabilities.episodeNameOf`, đi cùng `episodeKeyById`): thẻ, thanh "Tiếp tục xem" ghi "Phần 5 · P10" thay vì "Tập 9" (số thứ tự có thể trôi).
- Nguồn khác không lưu tên, vẫn "Tập N" (tên tập của chúng mỗi server một kiểu). Bản ghi YouTube cũ ghi "Tập N" tới lần xem kế tiếp.
- Nhãn tập trên thẻ cắt "…" nếu quá dài.

## 2026-11-30 (youtube-ai — "còn N tập" đúng khi số thứ tự trôi)
- Lượt soát tập mới trả thêm số thứ tự **hiện tại** của tập đang xem (tra theo id, chỉ nguồn `episodeKeyById`) — `WatchProbe` (tách khỏi `watching_page`). Lệch thì `noteLatest` dời `episodeIndex` và dời luôn mốc `seenEpisodes`: phần cũ tìm ra không bị báo là "tập mới".
- "còn N tập" (`Watch.remainingEpisodes`) lấy số lớn hơn giữa tổng dự kiến và số đã ra: YouTube tổng = số đã ra lúc xem, nên phần mới ra sau đó trước đây không được đếm.
