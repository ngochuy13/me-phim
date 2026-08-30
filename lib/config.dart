/// Cấu hình toàn cục cho app.
class AppConfig {
  AppConfig._();

  // ----- Đồng bộ nhiều máy -----
  //
  // Web API key của Firebase là **public theo thiết kế** (nằm sẵn trong mọi bản
  // build). Cái giữ an toàn là Firestore Rules + độ dài mã đồng bộ, không phải
  // việc giấu key: mọi thứ ghi lên Firestore đều đã mã hoá bằng chính mã đồng
  // bộ, mà mã đó thì không bao giờ rời máy.
  //
  // Dùng chung project với các app cùng nhà, nhưng **vùng băm riêng** (xem
  // `SyncCode`) nên cùng một mã ở hai app vẫn ra hai document khác nhau.

  /// Web API key của project đồng bộ (Identity Toolkit + Firestore REST).
  static const String syncApiKey = 'AIzaSyDMhdI4N-Bl7ZqjukfqmVu0YcbzgD2bBPA';

  /// Project id — nằm trong URL Firestore REST.
  static const String syncProjectId = 'me-truyen-chu';
}
