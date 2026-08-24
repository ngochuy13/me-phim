# Prompt 2 — Loop tìm & giám sát nguồn phim mới

> Chạy bằng `/loop`. Ví dụ:
> - `/loop 6h <dán block dưới>` — chạy mỗi 6 tiếng
> - `/loop <dán block dưới>` — để model tự canh nhịp
>
> Prompt này **có state**: mỗi lần chạy đọc/ghi vào `doc/sources/registry.json`, nên chạy lại nhiều lần không bị trùng lặp.

---

# Goal
Duy trì một registry luôn cập nhật về các nguồn dữ liệu phim (API/catalog) mà app `me-phim` có thể dùng: cái nào còn sống, cái nào chết, có cái mới nào đáng thay không.

# State (đọc trước khi làm bất cứ gì)
- `doc/sources/registry.json` — danh sách nguồn đã biết. Chưa có thì tạo, khởi tạo `[]`.
- `doc/sources/CHANGELOG.md` — nhật ký thay đổi, append-only, mỗi entry có ngày.

Schema mỗi nguồn trong registry:
```json
{
  "id": "kebab-case-unique",
  "name": "Tên nguồn",
  "baseUrl": "https://...",
  "docsUrl": "https://... hoặc null",
  "type": "metadata | catalog | stream | subtitle | image",
  "auth": "none | api-key | oauth",
  "pricing": "free | freemium | paid",
  "coverage": { "vietnamese": true, "movies": true, "series": true, "subtitleVi": false },
  "legalNote": "điều khoản sử dụng / license, hoặc 'unknown'",
  "status": "healthy | degraded | dead | untested",
  "lastCheckedAt": "YYYY-MM-DD",
  "latencyMs": 0,
  "notes": "ghi chú ngắn"
}
```

# Mỗi lần chạy, làm đúng 3 bước

## Bước 1 — Health check nguồn đã biết
Với mỗi nguồn `status != "dead"`:
- Gọi thử 1 endpoint đại diện (search hoặc detail), đo latency, kiểm tra response schema có đổi không.
- Cập nhật `status`, `latencyMs`, `lastCheckedAt`.
- Nguồn fail 3 lần liên tiếp → đánh `dead`, ghi lý do vào `notes`.

## Bước 2 — Tìm nguồn mới
Search web tìm nguồn phim/metadata mà registry **chưa có**. Hướng tìm gợi ý (đừng lặp lại đúng 1 hướng mỗi lần, xoay vòng):
- Metadata & catalog: TMDB, OMDb, Trakt, JustWatch, Watchmode, Simkl…
- Nguồn Việt / phụ đề Việt: OpenSubtitles, subscene-like, các API cộng đồng VN.
- Ảnh/artwork: Fanart.tv, TVDB.
- Đọc thêm: awesome-list trên GitHub, public-apis, các repo client phim mới nổi.

Tiêu chí nhận vào registry — nguồn phải qua **hết** các cửa:
1. Có endpoint gọi thật được (đã test, không phải chỉ đọc doc).
2. **Có điều khoản sử dụng rõ ràng và cho phép dùng** — không ToS, hoặc ToS cấm → ghi vào registry với `legalNote` và `status: "untested"`, KHÔNG khuyến nghị tích hợp. Ưu tiên nguồn chính thức/có license.
3. Bổ sung được thứ registry hiện thiếu (đừng thêm nguồn thứ 5 làm y hệt 4 nguồn cũ).

## Bước 3 — Ghi & báo
- Update `registry.json` (dedupe theo `baseUrl` domain, không theo tên).
- Append vào `CHANGELOG.md`: `## YYYY-MM-DD` + bullet những gì đổi.
- Báo cho tao **ngắn gọn**, chỉ khi có thay đổi thật:
  - Nguồn mới đáng dùng + lý do (1 dòng)
  - Nguồn vừa chết / vừa degrade
  - Nguồn đang dùng trong code bị ảnh hưởng → chỉ rõ file
- **Không có gì đổi thì nói đúng 1 dòng "không có thay đổi"**, đừng viết report dài vô nghĩa.

# Ràng buộc
- KHÔNG tự sửa code app để đổi nguồn. Chỉ nghiên cứu + ghi registry. Muốn tích hợp thì tao sẽ bảo.
- KHÔNG commit gì cả.
- Rate limit: mỗi lần chạy gọi tối đa ~20 request, có delay giữa các call, đừng spam server người ta.
- Không bịa: chưa test được thì để `untested`, đừng ghi `healthy`.
