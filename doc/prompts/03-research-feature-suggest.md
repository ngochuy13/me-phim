# Prompt 3 — Research & đề xuất feature mới

> Prompt one-shot, chạy khi cần quyết định "làm gì tiếp theo". Output là backlog có xếp hạng, không phải list ý tưởng suông.

---

# Goal
Tìm ra **những feature đáng làm tiếp theo** cho `me-phim`, có bằng chứng và có xếp hạng, để tao quyết được trong 5 phút chứ không phải đọc 10 trang.

# Bước 1 — Hiểu app hiện tại (bắt buộc làm trước, đừng bỏ)
Đọc code thật trong `lib/`, liệt kê:
- App **đang có** feature gì (liệt kê thật, không đoán)
- Kiến trúc/state management/nguồn dữ liệu đang dùng
- Chỗ nào đang dở dang / TODO / stub

Không có bước này thì mọi đề xuất phía sau đều là đoán mò.

# Bước 2 — Research bên ngoài
Nghiên cứu app xem phim đang làm gì (Netflix, Disney+, FPT Play, Galaxy Play, POPS, Letterboxd, Trakt, Stremio, Jellyfin/Infuse). Với mỗi cái, rút ra:
- Feature nào là **table stakes** (thiếu là user thấy app thiếu chuyên nghiệp)
- Feature nào là **differentiator** (làm app khác biệt)
- Điều gì user **hay chê** (đọc review store, reddit, forum) — chỗ đau của họ chính là cơ hội của mình

Chú ý riêng bối cảnh VN: phụ đề Việt, thuyết minh, xem chung, tốc độ mạng, thói quen xem trên điện thoại, chia sẻ sang TV.

# Bước 3 — Đề xuất
Đưa ra **8–12 feature**, mỗi cái viết đúng format này, không dài dòng:

```
### <Tên feature>
- **Là gì**: 1–2 câu.
- **Vì sao**: bằng chứng từ Bước 2 (app nào đang làm / user phàn nàn gì).
- **User story**: "Là <ai>, tao muốn <gì>, để <lợi ích gì>".
- **Impact**: 1–5   **Effort**: 1–5   **Score**: Impact/Effort
- **Cần gì**: package / API / thay đổi kiến trúc.
- **Rủi ro**: kỹ thuật, pháp lý, hoặc chi phí.
```

Bắt buộc phân bổ đủ 3 nhóm:
- **Table stakes** — thiếu là chết (vd: continue watching, download offline, search tử tế)
- **Growth** — giữ chân user (vd: watchlist, gợi ý cá nhân hoá, notification phim mới)
- **Differentiator** — cược lớn, ít app VN làm (vd: xem chung realtime, AI tóm tắt không spoiler, auto-skip intro)

# Bước 4 — Chốt
- **Bảng xếp hạng** toàn bộ theo Score giảm dần.
- **Top 3 nên làm ngay** + lý do chọn, và roadmap 3 sprint gợi ý.
- **Danh sách KHÔNG nên làm lúc này** + lý do (cái này quan trọng ngang cái nên làm).

# Ràng buộc
- Không code gì hết. Đây là research.
- Không đề xuất feature mà app đã có sẵn — đó là lý do phải làm Bước 1.
- Ý tưởng nào chưa verify được thì ghi rõ "giả định", đừng trình bày như sự thật.
- Feature nào đụng bản quyền/pháp lý thì nói thẳng ra ở mục Rủi ro.
- Output ghi vào `doc/research/features-<YYYY-MM-DD>.md`.
