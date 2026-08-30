import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config.dart';

/// Một phiên Firebase ẩn danh.
class FirebaseSession {
  final String idToken;
  final String refreshToken;
  final String localId;

  const FirebaseSession({
    required this.idToken,
    required this.refreshToken,
    required this.localId,
  });
}

/// Lỗi xác thực Firebase — [message] đã là tiếng Việt cho người dùng.
class FirebaseAuthException implements Exception {
  final String message;
  const FirebaseAuthException(this.message);
  @override
  String toString() => message;
}

/// Mở/làm mới phiên Firebase **ẩn danh** qua Identity Toolkit REST — không cần
/// Firebase SDK, không cần `google-services.json`, chạy y hệt trên mọi nền tảng.
///
/// App không có khái niệm "tài khoản của tôi": Firestore Rules chỉ cần
/// `request.auth != null` để chặn người lạ quét bừa, còn "ai là chủ dữ liệu"
/// thì do mã đồng bộ quyết định (xem `SyncCode`). Mỗi máy là một user ẩn danh
/// khác nhau và **không** cần dùng chung tài khoản.
class FirebaseAuthRest {
  FirebaseAuthRest({http.Client? client, String? apiKey})
    : _client = client ?? http.Client(),
      _apiKey = apiKey ?? AppConfig.syncApiKey;

  final http.Client _client;
  final String _apiKey;

  static const _identityBase =
      'https://identitytoolkit.googleapis.com/v1/accounts';
  static const _secureTokenBase = 'https://securetoken.googleapis.com/v1/token';
  static const _timeout = Duration(seconds: 20);

  /// Tạo/mở một phiên ẩn danh — không email, không mật khẩu.
  ///
  /// Nhớ giữ lại [FirebaseSession.refreshToken]: mất nó là mất luôn user ẩn
  /// danh đó (không có cách đăng nhập lại), tuy với đồng bộ thì cũng chỉ tốn
  /// thêm một user mới chứ không mất dữ liệu.
  Future<FirebaseSession> signInAnonymously() async {
    final uri = Uri.parse('$_identityBase:signUp?key=$_apiKey');
    late final http.Response res;
    try {
      res = await _client
          .post(
            uri,
            headers: {'content-type': 'application/json'},
            body: jsonEncode({'returnSecureToken': true}),
          )
          .timeout(_timeout);
    } catch (_) {
      throw const FirebaseAuthException('Không kết nối được máy chủ xác thực.');
    }
    final body = _decode(res);
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw FirebaseAuthException(_mapError(body));
    }
    return FirebaseSession(
      idToken: body['idToken']?.toString() ?? '',
      refreshToken: body['refreshToken']?.toString() ?? '',
      localId: body['localId']?.toString() ?? '',
    );
  }

  /// Làm mới idToken đã hết hạn (idToken sống ~1 giờ).
  Future<FirebaseSession> refresh(String refreshToken) async {
    final uri = Uri.parse('$_secureTokenBase?key=$_apiKey');
    late final http.Response res;
    try {
      res = await _client
          .post(
            uri,
            headers: {'content-type': 'application/x-www-form-urlencoded'},
            body: {
              'grant_type': 'refresh_token',
              'refresh_token': refreshToken,
            },
          )
          .timeout(_timeout);
    } catch (_) {
      throw const FirebaseAuthException('Không kết nối được máy chủ xác thực.');
    }
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw const FirebaseAuthException('Phiên đồng bộ đã hết hạn.');
    }
    final body = _decode(res);
    return FirebaseSession(
      idToken: body['id_token']?.toString() ?? '',
      refreshToken: body['refresh_token']?.toString() ?? refreshToken,
      localId: body['user_id']?.toString() ?? '',
    );
  }

  Map<String, dynamic> _decode(http.Response res) {
    try {
      final decoded = jsonDecode(utf8.decode(res.bodyBytes));
      return decoded is Map<String, dynamic> ? decoded : <String, dynamic>{};
    } catch (_) {
      return <String, dynamic>{};
    }
  }

  /// Dịch mã lỗi Firebase sang thông điệp tiếng Việt.
  String _mapError(Map<String, dynamic> body) {
    final code = body['error'] is Map
        ? (body['error']['message']?.toString() ?? '')
        : '';
    if (code.startsWith('ADMIN_ONLY_OPERATION') ||
        code.startsWith('OPERATION_NOT_ALLOWED')) {
      // Chỉ gặp khi chưa bật Anonymous trong Firebase Console.
      return 'Project Firebase chưa bật đăng nhập ẩn danh '
          '(Authentication -> Sign-in method -> Anonymous).';
    }
    if (code.startsWith('TOO_MANY_ATTEMPTS')) {
      return 'Thử quá nhiều lần, vui lòng thử lại sau ít phút.';
    }
    return 'Xác thực thất bại. Vui lòng thử lại.';
  }

  void dispose() => _client.close();
}
