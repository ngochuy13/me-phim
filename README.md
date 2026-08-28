# 🎬 ME phim

Ứng dụng xem phim (streaming) viết bằng **Flutter**, hỗ trợ đa nền tảng (Android / iOS / macOS / Web). Giao diện theo phong cách **Liquid Glass**, có nguồn phim mặc định là **MamPhim** (Vietsub: phim lẻ, phim bộ, anime) và được thiết kế để dễ dàng mở rộng thêm nhiều nguồn khác.

## ✨ Tính năng

- **Trang chủ** — danh sách phim mới với bộ lọc (thể loại, quốc gia, năm, sắp xếp) và tìm kiếm theo từ khoá (có debounce + lịch sử tìm kiếm).
- **Chi tiết phim** — backdrop mờ + poster, trạng thái, mô tả (thu gọn/mở rộng), danh sách tập nạp lười (lazy loading).
- **Player** — phát phim native với `media_kit` (libmpv) hỗ trợ HLS/m3u8.
- **Xem tiếp** — lưu tiến độ xem cục bộ qua `shared_preferences`, tiếp tục xem từ nơi đã dừng.
- **Đa nguồn (kiến trúc plugin)** — nguồn nào không hỗ trợ tính năng nào thì tắt cờ tương ứng trong `SourceCapabilities`.
- **Theme tối/sáng** theo hệ thiết kế Liquid Glass (xem `lib/theme/tokens.dart`).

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
├── widgets/                  # Cinema-style: poster grid, cover, skeleton, status views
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
flutter test
```

## 🛠 Công nghệ chính

| Mục | Công nghệ |
|-----|-----------|
| Framework | Flutter (Material 3) |
| Networking | `http` |
| Player | `media_kit` / `media_kit_video` (+ libs native), `chewie`/`video_player` |
| Ảnh | `cached_network_image` |
| Lưu trữ cục bộ | `shared_preferences` |
| Mạng | `connectivity_plus` |

## 📄 Giấy phép

Xem [LICENSE](./LICENSE).
