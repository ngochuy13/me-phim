# Nguồn mamphim.space — Recon API

> Recon ngày 2026-08-24. Cập nhật mỗi lần phát hiện endpoint/schema mới.

## Tổng quan

- **Frontend**: Next.js App Router (turbopack, Cloudflare) — **không có REST dùng chung**
  trên `mamphim.space` (chỉ RSC flight payload, không `__NEXT_DATA__`).
- **Backend thật**: `https://api.mamphim.site/api` (khác domain với frontend — tìm ra
  bằng cách grep string trong JS chunk).
- **Phiên bản api** nằm ở segment **`/v1/`** giữa base và resource:
  `https://api.mamphim.site/api/v1/...` (thiếu `/v1/` → 404 "Cannot GET").
- **Envelope**: `{"status": bool, "message": str, "result": <data>, "statusCode": int}`.
  `result` chứa dữ liệu (object/list/string tuỳ endpoint).

```
GET https://api.mamphim.site/api/v1/<resource>/<action>?<params>
```

Header khuyến nghị: `Accept: application/json` + UA trình duyệt thật. Không cần
Origin/Referer.

## Endpoint quan trọng (đã kiểm chứng hoạt động)

| Endpoint | Mô tả | Param | Kết quả `result` |
|---|---|---|---|
| `GET /v1/movies/hot` | Phim nổi bật | — | `list` movies đầy đủ |
| `GET /v1/movies/filterV2` | **Danh sách + lọc + tìm kiếm** | xem bên dưới | `{items, current_page, total_pages, total, has_more}` |
| `GET /v1/movies/detail/<public_id>` | Chi tiết phim | — | object movie (episodes rỗng) |
| `GET /v1/movies/seasons?mId=<id>` | Danh sách tập theo season | `mId` = `public_id` | `list` season, mỗi season có `episodes[]` (kèm `versions[]`) |
| `GET /v1/genres/list` | Thể loại | — | `list` `{_id, name, slug}` |
| `GET /v1/countries/list` | Quốc gia | — | `list` `{_id, name, slug}` |
| `GET /v1/config/list` | Config site (ads, link social…) | — | object |
| `GET /v1/player/getLink?movie_id=<id>` | Lấy link player | `movie_id` | **string**: URL embed (`/api/v1/player/embed?id=<id>`) |
| `GET /v1/player/embed?id=<id>` | Trang player tự-host | `id` | **HTML** chứa JSON `const data = {...}` với link m3u8 |

### `filterV2` params (`/v1/movies/filterV2?limit=N&page=N&...`)

Tất cả đều optional; nguồn tự nối `key=value` bằng `&`.

| Param | Ý nghĩa | Ghi chú |
|---|---|---|
| `limit` | số item/trang | mặc định 20 |
| `page` | số trang (1-based) | — |
| `keyword` | tìm kiếm theo tên (không dấu) | cùng `q`/`search`/`title` cũng chạy — dùng `keyword` |
| `genres` | lọc theo `_id` thể loại | từ `genres/list` |
| `countries` | lọc theo `_id` quốc gia | từ `countries/list` |
| `type` | `1`=phim lẻ, `2`=phim bộ | — |
| `year` | lọc năm | — |
| `sort_by` | thứ tự | `view` có tác dụng (xem `topViews`) |
| `sort` | thứ tự (chuỗi tùy ý, không lỗi) | — |

Không có page-size cố định giữa các nguồn; `filterV2` trả `total` để tính số trang.
`has_more` cho biết còn trang sau.

### Schema `result` của `filterV2`

```
{
  "items": [ Movie ], "currentPage": 1, "totalPages": 20834,
  "totalItems": 41667, "total": 41667, "has_more": true
}
```

### Schema `Movie` (list/detail giống nhau; `episodes` chỉ rỗng ở list & detail v1)

Các field đã thấy:

```
_id, public_id (=_id), original_title, english_title, title, slug,
type (1 lẻ / 2 bộ), status ("On Going"/"Completed"), overview,
trailer_url, release_date, is_copyright, sub_docquyen, chieurap,
runtime, quality ("FHD"...), year, view, rating, publish, lang,
imdb_rating, latest_season, total_episodes, latest_episode ({season:ep}),
episode_current ("Tập 9"), origin_country[], actor_names[], lang_key[],
tmdb{id,vote_average}, imdb{id,vote_average}, images{posters[],backdrops[]},
countries[{_id,name,slug}], genres[{_id,name,slug}], episodes[] (rỗng trừ khi nguồn khác)
```

**Ảnh** — `images.posters[]` / `images.backdrops[]` là list `{path, type}`:
- path tuyệt đối http (`https://phimimg.com/...`, `https://phim.nguonc.com/...`) → dùng thẳng.
- path tương đối `/gLKOYIMy...jpg` → tiền tố **`https://image.tmdb.org/t/p/w500`**
  (đã kiểm chứng 200 image/jpeg).

### Tập phim — `seasons?mId`

```
GET /v1/movies/seasons?mId=<public_id>
→ [ { "_id": "<id>_season_3", "name": "Season 3", "episode_count": 9,
      "season_number": 3,
      "episodes": [ { "_id": "03-iTTNCSt6...", "episode_number": 1, "name": "1",
                      "air_date": "04-07-2026", "image_path": "...",
                      "season_number": 3,
                      "versions": [ {"_id": "dNqbGBOljiM...", "type": 1}, ... ],
                      "has_parts": false, "parts_count": 1 } ] } ]
```

- Phim bộ trả nhiều season; mỗi tập có `versions[]` (các server phát cho cùng 1 tập).
- `type` trong version là thể loại server (1 = vietsub…).

### Link phát trực tuyến — `player/getLink` + `player/embed`

```
GET /v1/player/getLink?movie_id=<id>
→ result (string) = "https://api.mamphim.site/api/v1/player/embed?id=<id>"
```

Mở URL embed → HTML. Trong HTML có JS `const data = {...}` nhúng **link m3u8**:

```
data = {
  "movieIdHashed": <id>, "id": <id>, "typeMovie": "series", "slugMovie": "...",
  "episode": { "id":"1","name":"1","server":"Vietsub (PA)","slug":"tap-1","type":"m3u8",
               "link":"https://v7.kkphimplayer7.com/20260704/17WYGn3j/index.m3u8" },
  "qualitySources": [ {"id":"auto","url":"<m3u8>","name":"Auto"} ],
  "otherServers": [ {"id":"1","server":"Vietsub #1 (OP)","link":"https://vip.opstream90.com/.../index.m3u8"},
                    {"id":"1","server":"Vietsub #1 (NC)","link":"https://sing.phimmoi.net/.../hls.m3u8"} ],
  "backendSubtitles": [], "nextEpisode": {...}, "CONFIG": {...}, "startTimeSec": 0
}
```

**m3u8 đã kiểm chứng phát thẳng** (200 `application/vnd.apple.mpegurl`, cần `Referer`).

### Chiến lược mapper cho me-phim

- **Danh sách phim (Phim mới / Nguồn)**: `filterV2` — mỗi trang 1 lần gọi.
- **Tìm kiếm**: `filterV2` + `keyword`.
- **Chi tiết**: `movies/detail/<id>` (có thể lấy từ mục danh sách luôn, vì schema giống).
- **Danh sách tập**: `seasons?mId` → gom mọi season, xếp theo `season_number` +
  `episode_number`.
- **Link phát**: `player/getLink?movie_id` → `player/embed?id` → bóc `const data`
  (JSON nhúng trong HTML) → lấy `qualitySources[0].url` (m3u8) hoặc `otherServers`.
  Vì embed trả HTML (không phải JSON), `resolveStream` phải parse ngữ cảnh:
  regex tìm `const data = {...}` rồi `json.decode`. **Giới hạn**: không dùng thêm
  dependency parse HTML — self-hosted player nên regex bóc blob JSON là đủ.

## Giới hạn / caveat

- `season/episodes?sId&type` **404** (chỉ `seasons?mId` là đường công khai hoạt động).
- `detail` và list trả `episodes: []` — danh sách tập **phải** lấy từ `seasons?mId`.
- `topViews` cần `range` hợp lệ (`day/week/month/year`), `today` 400.
- API đứng sau Cloudflare, có thể rate-limit — cần delay lịch sự giữa request.
- `config/list` chứa ads; không cần cho app phim.

## Các endpoint nguồn khác (đã map nhưng chưa cần dùng)

`/user/*` (login, playlist, favorites), `/comment/*`, `/w2g/*` (xem chung),
`/favorite/*`, `/notification/*`, `/payment/*`, `/continueWatching/*`,
`/auth/*`, `/casts/*`. `continueWatching` lưu tiến độ xem — tiềm năng cho
`WatchProgress` server sau này (hiện chỉ dùng local).
