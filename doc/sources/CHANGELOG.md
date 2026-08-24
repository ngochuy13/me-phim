# Sources Registry — CHANGELOG

## 2026-08-24

- **Khởi tạo registry.** Thêm 3 nguồn đầu tiên.
- **mamphim** — health check: `healthy` (200, 351ms). `filterV2`, `hot`, `getLink`, `genres/list` nguyên vẹn schema. (Nguồn chính đang dùng trong app.)
- **tvmaze** — nguồn **mới**, `healthy` (200, ~1.2s). Metadata phim bộ/TV quốc tế, CC BY-SA 4.0, không cần key. Bổ sung gap metadata nước ngoài (không trùng mamphim VN).
- **opensubtitles** — nguồn mới, `untested`. Gap phụ đề Việt, nhưng cần API key để test live (403 khi thiếu key).
