import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../config.dart';
import '../json.dart';

/// Một document đồng bộ đọc về từ Firestore.
class SyncDoc {
  /// Gói dữ liệu đã mã hoá (xem `SyncCrypto`).
  final String blob;

  /// Thời điểm máy ghi đặt vào, tính bằng ms epoch. Chỉ để hiện "đồng bộ lúc
  /// nào" — **không** dùng để trộn: việc trộn đã do dấu thời gian bên trong
  /// từng mục quyết định.
  final int updatedAt;

  /// Tên máy ghi lần cuối, hiện trong UI cho dễ hình dung.
  final String device;

  const SyncDoc({
    required this.blob,
    required this.updatedAt,
    required this.device,
  });
}

/// Đọc/ghi **một** document Firestore qua REST — không cần Firebase SDK, không
/// cần `google-services.json`, chạy y hệt nhau trên mọi nền tảng.
///
/// Chỉ đụng tới đúng `sync/{docId}`. Không truy vấn, không liệt kê collection:
/// Rules cấm, và cũng không có nhu cầu — máy chỉ cần lấy đúng document của mã
/// đồng bộ nó đang giữ.
class FirestoreDoc {
  FirestoreDoc({http.Client? client, String? projectId})
    : _client = client ?? http.Client(),
      _projectId = projectId ?? AppConfig.syncProjectId;

  final http.Client _client;
  final String _projectId;

  static const _timeout = Duration(seconds: 20);

  /// Giới hạn cứng của Firestore là 1 MiB/document; chặn sớm ở ~900 KB để còn
  /// chỗ cho phần bao ngoài JSON và để lỗi hiện ra bằng tiếng Việt thay vì một
  /// mã 400 khó hiểu. Trùng con số trong Rules.
  static const maxBlobBytes = 900000;

  Uri _uri(String docId) => Uri.parse(
    'https://firestore.googleapis.com/v1/projects/$_projectId'
    '/databases/(default)/documents/sync/$docId',
  );

  /// Lấy document. Trả `null` khi **chưa có** (404) — đó là trạng thái bình
  /// thường ở máy đầu tiên bật đồng bộ, không phải lỗi.
  Future<SyncDoc?> get(String docId, {required String idToken}) async {
    final res = await _send(
      () => _client.get(_uri(docId), headers: _headers(idToken)),
    );
    if (res.statusCode == 404) return null;
    _throwIfBad(res);
    final fields = _decode(res)['fields'];
    if (fields is! Map) return null;
    return SyncDoc(
      blob: Json.text(_value(fields['blob'])),
      updatedAt: Json.integer(_value(fields['updatedAt'])),
      device: Json.text(_value(fields['device'])),
    );
  }

  /// Ghi đè document. PATCH không kèm `updateMask` nên nó **thay cả document**
  /// và tự tạo nếu chưa có — đúng cái mình muốn: gói đồng bộ luôn được ghi
  /// trọn vẹn chứ không vá từng mảnh.
  Future<void> put(
    String docId, {
    required String idToken,
    required String blob,
    required int updatedAt,
    required String device,
  }) async {
    if (blob.length > maxBlobBytes) {
      throw const SyncNetworkException(
        'Dữ liệu quá lớn để đồng bộ (giới hạn 1 MB mỗi tài khoản). '
        'Thử xoá bớt phim trong danh sách.',
      );
    }
    final body = jsonEncode({
      'fields': {
        'blob': {'stringValue': blob},
        'updatedAt': {'integerValue': updatedAt.toString()},
        'device': {'stringValue': device},
      },
    });
    final res = await _send(
      () => _client.patch(_uri(docId), headers: _headers(idToken), body: body),
    );
    _throwIfBad(res);
  }

  Map<String, String> _headers(String idToken) => {
    'authorization': 'Bearer $idToken',
    'content-type': 'application/json',
  };

  Future<http.Response> _send(Future<http.Response> Function() call) async {
    try {
      return await call().timeout(_timeout);
    } catch (_) {
      throw const SyncNetworkException('Không kết nối được máy chủ đồng bộ.');
    }
  }

  /// Firestore trả giá trị theo kiểu có gắn nhãn (`{"stringValue": "..."}`),
  /// gỡ một lớp là ra giá trị thật. Kiểu nào cũng chỉ có đúng một khoá.
  static Object? _value(Object? field) {
    if (field is! Map || field.isEmpty) return null;
    return field.values.first;
  }

  Map<String, dynamic> _decode(http.Response res) {
    try {
      final decoded = jsonDecode(utf8.decode(res.bodyBytes));
      return decoded is Map<String, dynamic> ? decoded : <String, dynamic>{};
    } catch (_) {
      return <String, dynamic>{};
    }
  }

  void _throwIfBad(http.Response res) {
    if (res.statusCode >= 200 && res.statusCode < 300) return;
    if (res.statusCode == 401) {
      // Token sống ~1 giờ; tầng trên bắt lỗi này để làm mới rồi thử lại.
      throw const SyncAuthException('Phiên đồng bộ hết hạn.');
    }
    if (res.statusCode == 403) {
      throw const SyncNetworkException(
        'Firestore từ chối truy cập — kiểm tra lại Rules của project '
        '(xem docs/dong-bo-khong-can-be.md).',
      );
    }
    final message = Json.text(
      (_decode(res)['error'] as Map?)?['message'],
      or: 'HTTP ${res.statusCode}',
    );
    throw SyncNetworkException('Đồng bộ thất bại: $message.');
  }

  void dispose() => _client.close();
}

/// Gọi Firestore hỏng — [message] đã là tiếng Việt cho người dùng.
class SyncNetworkException implements Exception {
  final String message;
  const SyncNetworkException(this.message);
  @override
  String toString() => message;
}

/// idToken hết hạn — làm mới rồi gọi lại là xong.
class SyncAuthException extends SyncNetworkException {
  const SyncAuthException(super.message);
}
