# Prompt 1 — Optimize Code + UI + UX

> Dán nguyên block dưới vào Claude Code. Có thể thêm scope phía sau, vd: `... Scope: lib/features/player`

---

# Goal
Nâng chất lượng app lên chuẩn senior/production: code sạch, UI nhất quán, UX mượt. Không phải "chạy được là xong".

Scope: toàn bộ `lib/` (hoặc thư mục tao chỉ định).

# Cách làm
Đi tuần tự 3 vòng, KHÔNG nhảy cóc. Mỗi vòng phải liệt kê findings trước khi sửa.

## Vòng 1 — CODE
Đọc thực tế code trước, đừng đoán. Tìm và fix:
- **Kiến trúc**: file/widget > 200 dòng phải tách; logic nghiệp vụ nằm trong widget phải kéo ra service/controller; không prop-drilling quá 2 tầng.
- **DRY**: literal/logic lặp >= 2 lần → extract ra const/util/widget dùng chung. Có helper sẵn thì gọi, đừng viết lại.
- **Control flow**: early return, guard clause. Không if/else lồng > 2 tầng, không ternary lồng nhau trong build().
- **Type safety**: không `dynamic`, không `!` bừa bãi, model phải có type rõ ràng + `fromJson`/`toJson` an toàn với field null.
- **Dead code**: xoá code comment-out, branch không bao giờ chạy, import thừa, asset không dùng.
- **Async**: `Future.wait` cho call song song, timeout cho mọi network call, mọi `await` có xử lý lỗi, không `async` trong `initState` mà thiếu `mounted` check.
- **Rác**: `print()` → logger; magic number/string → constant có tên.

## Vòng 2 — UI
- **Perf render**: thêm `const` mọi chỗ có thể; tách widget con để giới hạn phạm vi rebuild; `ListView.builder`/`SliverList` thay vì `Column` trong `SingleChildScrollView` cho list dài; `cacheExtent` hợp lý; ảnh phải có cache + `resizeWidth` (không load ảnh 4K vào thumbnail 120px).
- **Design system**: mọi màu/spacing/radius/typography lấy từ `ThemeData` + token tập trung, cấm hardcode `Color(0x...)` rải rác trong widget.
- **Theme**: light + dark đều đúng, không chữ đen trên nền đen. Test cả 2 mode.
- **Responsive**: chạy đúng ở màn hẹp (360dp), tablet, và web. Không overflow. Không `MediaQuery.of(context).size` hardcode magic breakpoint.
- **Motion**: transition/animation mượt, có easing thật (không linear), tôn trọng `MediaQuery.disableAnimations`.

## Vòng 3 — UX
- **4 trạng thái bắt buộc** cho mọi màn có data: loading (skeleton/shimmer, KHÔNG spinner giữa màn), empty (có CTA), error (có nút retry + message người thường đọc hiểu, không phơi stack trace), success.
- **Offline / mạng yếu**: có cache và báo trạng thái, không treo vô hạn.
- **Điều hướng**: back luôn đoán được, không mất state khi quay lại, deep link không vỡ.
- **Tap target** >= 44dp, có phản hồi chạm (ripple/haptic).
- **Accessibility**: `Semantics` cho icon-only button, contrast >= 4.5:1, chữ scale được theo `textScaleFactor`.

# Ràng buộc
- Sửa từng nhóm nhỏ, KHÔNG rewrite hàng loạt trong 1 phát.
- Không đổi behavior mà không báo. Có thay đổi behavior → nói rõ trong report.
- Không thêm dependency mới nếu chưa hỏi tao.
- Risk thật thì gắn `TODO(BE)` / note rõ ràng, đừng giấu.

# Gate trước khi báo done
1. `flutter analyze` → **0 issues** (bắt buộc)
2. `dart format --set-exit-if-changed lib test` → pass
3. `flutter test` → pass (nếu có test)
4. Self-review lại diff một lượt theo checklist trên

# Output
Report gọn:
- Đã fix gì (nhóm theo Code / UI / UX)
- Cái gì cố tình bỏ qua và tại sao
- Behavior thay đổi (nếu có)
- Top 3 việc nên làm tiếp
