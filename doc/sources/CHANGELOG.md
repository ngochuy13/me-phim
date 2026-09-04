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
