import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:isolate';

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:http/http.dart' as http;

import '../api_types.dart';
import '../app_log.dart';
import '../movie_backend.dart';

/// Đầu gọi HTTP dùng chung cho mọi nguồn: dựng URL, gắn header, timeout, log,
/// **tự nhảy sang tên miền dự phòng khi một tên miền chết**, thử lại một lần
/// khi 401, và quy lỗi mạng về [ApiException] tiếng Việt.
///
/// Nguồn mới chỉ khai [baseUrls] / [logName] / [httpClient], viết [headers] và
/// [unwrap] cho đúng envelope của mình — không chép lại try/catch/timeout nữa.
mixin SourceHttp on MovieBackend {
  /// Timeout mặc định cho mọi request.
  static const Duration _defaultTimeout = Duration(seconds: 20);

  /// Thời gian chờ tối đa cho mỗi request. Nguồn nào chậm có thể ghi đè getter.
  Duration get timeout => _defaultTimeout;

  /// Host chính + các host dự phòng **của cùng một backend**. Phần tử đầu là
  /// mặc định; một host thì không tốn thêm request nào.
  List<String> get baseUrls;

  /// Vị trí host đang dùng trong [baseUrls].
  int _hostIndex = 0;

  String get baseUrl => baseUrls[_hostIndex];

  /// Nhãn hiện trong log lúc debug.
  String get logName;

  http.Client get httpClient;

  /// Header cho mỗi request. [json] = có body JSON, [auth] = cần token.
  Map<String, String> headers({required bool auth, required bool json});

  /// Bóc envelope của nguồn -> phần dữ liệu, hoặc ném [ApiException].
  Future<dynamic> unwrap(http.Response res);

  Future<dynamic> get(
    String path,
    Map<String, dynamic> query, {
    bool auth = false,
  }) => _send('GET', path, query, auth: auth);

  Future<dynamic> post(
    String path,
    Map<String, dynamic> payload, {
    bool auth = false,
  }) => _send('POST', path, const {}, auth: auth, body: payload);

  /// Lấy **body HTML** nguyên vẹn (không decode JSON) — dùng cho trang player
  /// embed trả HTML ẩn JSON.
  ///
  /// [path] là đường dẫn tương đối theo [baseUrl], **hoặc URL tuyệt đối** khi
  /// nguồn trả thẳng link embed — URL tuyệt đối giữ nguyên, không ghép base
  /// (ghép vào là ra `.../api/v1/https://...` rồi 404).
  Future<String> getBody(String path, Map<String, dynamic> query) async {
    if (_isAbsolute(path)) return _getBody(_withQuery(Uri.parse(path), query));
    final hosts = baseUrls;
    for (var attempt = 0; attempt < hosts.length; attempt++) {
      final index = (_hostIndex + attempt) % hosts.length;
      final uri = _uri(hosts[index], path, query);
      try {
        final res = await httpClient
            .get(uri, headers: headers(auth: false, json: false))
            .timeout(timeout);
        _log('GET', uri, status: res.statusCode);
        healthy.value = true;
        if (index != _hostIndex) {
          _hostIndex = index;
          _logHostSwitch(hosts[index]);
        }
        return utf8.decode(res.bodyBytes);
      } catch (e) {
        _log('GET', uri, error: e);
      }
    }
    healthy.value = false;
    throw const ApiException('Không kết nối được máy chủ. Kiểm tra mạng.');
  }

  static bool _isAbsolute(String path) =>
      path.startsWith('http://') || path.startsWith('https://');

  Uri _uri(String base, String path, Map<String, dynamic> query) =>
      _withQuery(Uri.parse('$base/$path'), query);

  static Uri _withQuery(Uri uri, Map<String, dynamic> query) => query.isEmpty
      ? uri
      : uri.replace(
          queryParameters: query.map((k, v) => MapEntry(k, v.toString())),
        );

  /// Một lần GET trả body thô; lỗi mạng -> [ApiException] tiếng Việt.
  Future<String> _getBody(Uri uri) async {
    try {
      final res = await httpClient
          .get(uri, headers: headers(auth: false, json: false))
          .timeout(timeout);
      _log('GET', uri, status: res.statusCode);
      healthy.value = true;
      return utf8.decode(res.bodyBytes);
    } catch (e) {
      _log('GET', uri, error: e);
      healthy.value = false;
      throw const ApiException('Không kết nối được máy chủ. Kiểm tra mạng.');
    }
  }

  Future<dynamic> _send(
    String method,
    String path,
    Map<String, dynamic> query, {
    required bool auth,
    Map<String, dynamic>? body,
  }) async {
    final res = await _sendOverHosts(
      method,
      path,
      query,
      auth: auth,
      body: body,
    );
    return await unwrap(res);
  }

  /// Gửi request, **lỗi kết nối thì thử host dự phòng kế tiếp**. Host nào trả
  /// lời được sẽ thành host mặc định cho các request sau.
  ///
  /// Có response — kể cả `4xx`/`5xx` — nghĩa là host còn sống: trả thẳng cho
  /// [unwrap] xử lý, không nhảy host.
  Future<http.Response> _sendOverHosts(
    String method,
    String path,
    Map<String, dynamic> query, {
    required bool auth,
    Map<String, dynamic>? body,
  }) async {
    final hosts = baseUrls;
    for (var attempt = 0; attempt < hosts.length; attempt++) {
      final index = (_hostIndex + attempt) % hosts.length;
      final uri = _uri(hosts[index], path, query);
      try {
        final h = headers(auth: auth, json: body != null);
        final res =
            await (method == 'GET'
                    ? httpClient.get(uri, headers: h)
                    : httpClient.post(uri, headers: h, body: json.encode(body)))
                .timeout(timeout);
        _log(method, uri, status: res.statusCode);
        // Có response (kể cả 4xx/5xx) là host còn sống -> nguồn khoẻ.
        healthy.value = true;
        if (index != _hostIndex) {
          _hostIndex = index;
          _logHostSwitch(hosts[index]);
        }
        return res;
      } catch (e) {
        _log(method, uri, error: e);
      }
    }
    // Thử hết host mà vẫn không về được response -> nguồn đang lỗi.
    healthy.value = false;
    throw const ApiException('Không kết nối được máy chủ. Kiểm tra mạng.');
  }

  /// Body đã decode UTF-8 (giữ dấu tiếng Việt), `null` nếu không phải JSON.
  Future<dynamic> decodeBody(http.Response res) async {
    try {
      final bytes = res.bodyBytes;
      if (bytes.length < 16 * 1024) {
        return json.decode(utf8.decode(bytes));
      }
      return await Isolate.run(() => json.decode(utf8.decode(bytes)));
    } catch (_) {
      return null;
    }
  }

  void _log(String method, Uri uri, {int? status, Object? error}) {
    final path = uri.replace(queryParameters: null).toString();
    if (error != null) {
      final msg = error.toString().split('\n').first;
      AppLog.instance.error(logName, '$method $path — $msg');
    } else {
      final ok = status != null && status < 400;
      AppLog.instance.write(
        ok ? AppLogLevel.success : AppLogLevel.warn,
        logName,
        '$method $path → $status',
      );
    }
    if (!kDebugMode) return;
    final result = error != null ? 'ERR $error' : 'HTTP $status';
    developer.log('$method $uri  ->  $result', name: logName);
  }

  void _logHostSwitch(String host) {
    AppLog.instance.warn(logName, 'Chuyển sang host dự phòng: $host');
    if (!kDebugMode) return;
    developer.log('Chuyển sang host dự phòng: $host', name: logName);
  }
}
