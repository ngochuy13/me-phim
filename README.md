# 🎬 ME phim

Ứng dụng xem phim (streaming) viết bằng **Flutter**, hỗ trợ đa nền tảng (Android / iOS / macOS / Web). Giao diện theo phong cách **Liquid Glass**, có nguồn phim mặc định là **MamPhim** (Vietsub: phim lẻ, phim bộ, anime) và được thiết kế để dễ dàng mở rộng thêm nhiều nguồn khác.

## ✨ Tính năng

- **Trang chủ** — lưới phim mới + **hero carousel** thu gọn khi cuộn, bộ lọc
  (thể loại, quốc gia, năm, sắp xếp), tìm kiếm có debounce + lịch sử, cuộn vô
  hạn, kéo-refresh.
- **Chi tiết phim** — backdrop mờ + poster, trạng thái, mô tả thu gọn/mở rộng,
  danh sách tập nạp lười kèm **vạch tiến độ từng tập**, dòng **phim liên quan**
  (tự ẩn khi nguồn không hỗ trợ — không bao giờ làm sập màn).
- **Player** — phát native với `media_kit` (libmpv), hỗ trợ HLS/m3u8, chỉnh tốc
  độ và chất lượng.
- **Xem tiếp** — thanh "tiếp tục xem" ghim sẵn, tiến độ lưu cục bộ, mở lại là
  seek đúng chỗ đã dừng.
- **Ẩn phim khỏi "Đang xem"** — xem thử một tập rồi bỏ thì vuốt trái cho nó
  rời danh sách — **ẩn chứ không xoá**, vị trí phát dở còn nguyên, xem lại là
  tự hiện ra. Thanh "Đang ẩn N phim" + **Xem** luôn còn đó để lấy lại,
  snackbar có **Hoàn tác**, phim đã ẩn không tính vào chấm đỏ "tập mới" và
  cũng không tốn lượt dò. Trạng thái ẩn **đồng bộ giữa các máy** theo dấu thời gian riêng của nó, tách khỏi dấu tiến độ: máy A xem thêm còn máy B giấu thì giữ **cả hai** việc, và bỏ ẩn ở máy này không bị gói cũ của máy kia ẩn lại.
- **Tìm kiếm** — gợi ý theo lịch sử, xoá **từng** từ khoá chứ không chỉ xoá sạch.
- **Sao lưu & đồng bộ** — xuất/nhập tiến độ xem ra file JSON; nhập là **trộn**,
  chỉ tiến không lùi, nhập qua nhập lại không mất chỗ đang xem.
- **Đồng bộ nhiều máy** — bật ở một máy để lấy **mã đồng bộ 20 ký tự**, gõ lại mã
  đó ở máy khác là chung danh sách đang xem và chỗ xem dở. Không có backend
  riêng: dữ liệu **mã hoá AES-256-GCM** bằng chính mã đó rồi mới nằm trên
  Firestore — mất mã là không ai đọc được, kể cả chỗ lưu. Cài đặt riêng từng máy
  (nguồn, bộ lọc) **không** bị máy kia đè.
- **Chấm "N tập mới"** — phim bộ đang theo dõi ra tập mới thì hiện số ngay trên
  thẻ; mở ra xem là mốc "đã thấy" nhảy lên, không báo lại.
- **Đa nguồn (kiến trúc plugin)** — nguồn nào không hỗ trợ tính năng nào thì tắt
  cờ tương ứng trong `SourceCapabilities`, UI tự ẩn phần đó.
- **Ẩn nguồn đã chết** — site đóng cửa hoặc đổi tên miền thì bấm nút mắt ở tab
  Nguồn cho nó rời danh sách; thanh "Đang ẩn N nguồn" + **Xem** luôn còn đó để
  hiện lại, và **không bao giờ ẩn được nguồn đang dùng** (ẩn xong là hết đường
  đổi nguồn). Danh sách đã ẩn **đi theo file sao lưu kể cả khi không lấy cài
  đặt** (nguồn chết là chết ở mọi máy) và trộn theo dấu thời gian riêng của từng
  nguồn: hai máy giấu hai nguồn khác nhau thì giữ cả hai, còn giấu/hiện cùng một
  nguồn thì bên ra tay sau thắng — bỏ ẩn ở máy này không bị file cũ của máy kia
  ẩn lại.
- **Theme tối/sáng** theo hệ thiết kế Liquid Glass (xem `lib/theme/tokens.dart`).

## 📱 Giao diện & mobile

Cùng bộ token và cùng luật bố cục với [me-truyen-chu](../me-truyen-chu) — app
chuẩn của bộ:

- **Token tập trung** — `theme/tokens.dart` giữ `AppPalette` / `AppSpace` /
  `AppControl` / `AppMotion`; không có màu hay khoảng cách "chế" rải trong page.
- **Responsive thật** — `Breakpoints` + `ContentWidth`. Lưới poster: **2 cột
  trên điện thoại** (poster một cột biến lưới phim thành danh sách chữ), 3 cột
  từ 820px, **cap cứng 4 cột** vì poster dọc hơn bìa truyện — chia tiếp là ô
  nhỏ xíu.
- **Skeleton theo đúng hình** của nội dung sắp hiện, không phải spinner giữa
  màn — dữ liệu về thì không có cú nhảy bố cục.
- **Empty & error luôn có lối ra** — mọi màn "chưa có gì" kèm một nút đưa người
  dùng đi tiếp, mọi lỗi đều có "Thử lại". Không có ngõ cụt.
- **Phân trang dùng chung** — `PaginatedListController` gom `page` / `loading` /
  `hasMore` / dedup / chống race khi đổi bộ lọc nhanh. Lỗi tải thêm được **giữ
  lại** thay vì nuốt im, nên không còn vòng lặp gọi lại API đang hỏng mỗi lần
  chạm đáy.

## 🧱 Kiến trúc

Ứng dụng được tổ chức theo hướng **multi-source**: mọi nguồn phim triển khai cùng một hợp đồng `MovieBackend`, nên UI không quan tâm dữ liệu đến từ đâu.

```
lib/
├── main.dart                 # Điểm vào: nạp Prefs, khởi tạo media_kit, dựng AppShell
├── pages/                    # Các màn hình
│   ├── app_shell.dart        # Khung chính (NavigationRail + đổi nguồn)
│   ├── home_page.dart        # Phim mới + bộ lọc + tìm kiếm
│   ├── detail_page.dart      # Chi tiết phim + danh sách tập
│   ├── player_page.dart      # Trình phát video
│   ├── watching_page.dart    # Xem tiếp (tiến độ cục bộ)
│   ├── search_page.dart      # Tìm kiếm + lịch sử
│   ├── source_page.dart      # Chọn nguồn phim
│   └── log_page.dart         # Log ứng dụng
├── services/
│   ├── movie_backend.dart    # Hợp đồng (abstract) của một nguồn phim
│   ├── movie_api.dart        # Facade phía giao diện gọi
│   ├── source/               # Định nghĩa nguồn, capabilities, máy map
│   ├── sources/mamphim/      # Nguồn MamPhim: backend + mapper
│   └── ...                   # prefs, watch_progress, search_history…
├── models/                   # watch, category, episode, movie
├── widgets/                  # Cinema-style: poster grid, cover, skeleton,
│                             # status_views, pill_choice, section_header,
│                             # paginated_list_controller, collapsing_hero
└── theme/                    # tokens, app_theme, glass_card (Liquid Glass)
```

### Hợp đồng nguồn phim (`MovieBackend`)

Mỗi nguồn chỉ cần hiện thực những gì **ba màn chính** cần:

| Màn | Phương thức |
|-----|-------------|
| Phim mới (danh sách + lọc + tìm) | `fetchMovies`, `searchMovies`, `fetchCategories`, `fetchCountries` |
| Chi tiết + tập | `fetchMovieDetail`, `fetchEpisodes` |
| Player | `resolveStream` |

### Thêm một nguồn mới

1. Hiện thực `MovieBackend` cho nguồn đó.
2. Viết một `SourceMapper` (map dữ liệu nguồn → model chung).
3. Khai một `MovieSource` và thêm vào `SourceRegistry.all`.
4. Tính năng nào nguồn không hỗ trợ → tắt cờ trong `SourceCapabilities`.

Không cần đụng vào `models/` hay `pages/` — hệ thống tự xử lý phần còn lại.

### Nguồn MamPhim

- API thật: `https://api.mamphim.site/api/v1` (segment `/v1/` là bắt buộc, thiếu là 404).
- Danh sách: `movies/filterV2?...` → envelope `{status, result: {items, total}}`.
- Tập phim: `movies/seasons?mId=<public_id>`.
- Stream: `player/getLink?movie_id=` → `player/embed?id=` (HTML chứa JSON `const data = {...}` với `episode.link` m3u8 + `qualitySources[].url`).
- Ảnh: đường dẫn TMDB tương đối, prefix `https://image.tmdb.org/t/p/w500`.

Tài liệu recon đầy đủ nằm ở `doc/sources/mamphim.md`.

## 🚀 Chạy dự án

Yêu cầu: Flutter SDK `^3.12` trở lên (Dart `^3.12.2`).

```bash
# Cài dependency (dùng pnpm? không — đây là Flutter, dùng pub)
flutter pub get

# Chạy trên thiết bị/máy ảo
flutter run

# Build cho từng nền tảng
flutter build apk      # Android
flutter build ios      # iOS
flutter build macos    # macOS
flutter build web      # Web
```

> Lưu ý: player dùng `media_kit` (libmpv native). `MediaKit.ensureInitialized()` được gọi một lần ở `main()` — nhớ duy trì điều này nếu có thay đổi quy trình khởi động.

## 🧪 Kiểm thử

```bash
dart format lib/ test/
flutter analyze     # 0 issue
flutter test        # 111 test
```

Bao phủ phần **logic thuần** dễ hỏng âm thầm nhất:

| File test | Khoá lại điều gì |
|-----------|------------------|
| `paginated_list_controller_test.dart` | dedup giữa hai trang, nguồn quay vòng về trang 1, lỗi tải thêm không tự gọi lại, kết quả cũ không ghi đè kết quả mới, refresh không nháy về khung xương |
| `watch_progress_test.dart` | vị trí đúng theo (phim, mùa, tập), kẹp 0..1, trộn sao lưu chỉ tiến không lùi |
| `responsive_test.dart` | số cột theo bề rộng, `ContentWidth` không ép hẹp trên điện thoại |
| `widget_test.dart` | app dựng được, đủ 4 tab |
| `sync_test.dart` | mã đồng bộ (chuẩn hoá O/I/L, từ chối mã lạ, docId không lộ khoá, cùng mã ở app khác vẫn ra document khác), mã hoá (sai khoá không mở được, sửa một byte là phát hiện), và đồng bộ hai máy: máy xem xa hơn không bị dữ liệu cũ kéo lùi, gói bay lên mạng không lộ tên phim, token hết hạn thì tự làm mới, không có gì đổi thì không tốn lượt ghi |
| `hidden_sources_test.dart` | ẩn/hiện nguồn là vòng khép kín, không ẩn được nguồn đang dùng, luôn còn ít nhất một nguồn hiện ra, sao lưu mang danh sách đã ẩn sang máy khác (bỏ id rỗng/trùng), và trộn theo dấu thời gian từng nguồn: hai máy giữ cả hai, bên ra tay sau thắng, file bản cũ không lôi lại thứ vừa hiện lại |
| `hidden_watching_test.dart` | ẩn phim khỏi "Đang xem": tiến độ còn nguyên, hiện lại được, chấm đỏ và lượt dò bỏ qua phim đã ẩn, xem lại là tự hiện, và trộn hai trục độc lập (máy kia ẩn thì ẩn theo nhưng tiến độ vẫn tiến, gói cũ không ẩn lại thứ vừa hiện) |

## 🛠 Công nghệ chính

| Mục | Công nghệ |
|-----|-----------|
| Framework | Flutter (Material 3) |
| Networking | `http` |
| Player | `media_kit` / `media_kit_video` (+ libs native), `chewie`/`video_player` |
| Ảnh | `cached_network_image` |
| Lưu trữ cục bộ | `shared_preferences` |
| Đồng bộ | Firebase Auth ẩn danh + Firestore (REST), `crypto` / `encrypt` (AES-256-GCM) |
| Mạng | `connectivity_plus` |

## 📄 Giấy phép

Xem [LICENSE](./LICENSE).
