import 'dart:io';
import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

import 'sync_code.dart';

/// Phần trạng thái đồng bộ nằm lại trên máy giữa các lần mở app.
///
/// Cố ý **tách khỏi** gói dữ liệu đồng bộ: mã đồng bộ và refresh token là thứ
/// của riêng máy này, đẩy chúng lên Firestore thì chẳng khác nào cất chìa khoá
/// trong ổ.
class SyncStore {
  SyncStore(this._sp);

  final SharedPreferences _sp;

  static const _kCode = 'sync_code';
  static const _kRefreshToken = 'sync_refresh_token';
  static const _kLastAt = 'sync_last_at';
  static const _kFingerprint = 'sync_fingerprint';
  static const _kDevice = 'sync_device';

  /// Mã đồng bộ đang dùng; `null` nghĩa là chưa bật.
  SyncCode? get code => SyncCode.tryParse(_sp.getString(_kCode) ?? '');

  Future<void> saveCode(SyncCode code) async {
    // Đổi mã là trỏ sang document khác -> dấu vân tay cũ vô nghĩa, xoá đi cho
    // lần đồng bộ đầu chắc chắn đẩy lên.
    await _sp.remove(_kFingerprint);
    await _sp.setString(_kCode, code.normalized);
  }

  /// Refresh token của user ẩn danh Firebase. Giữ lại để lần sau khỏi tạo user
  /// mới — mỗi lần `signInAnonymously` là thêm một tài khoản rác trong project.
  String? get refreshToken => _sp.getString(_kRefreshToken);

  Future<void> saveRefreshToken(String token) =>
      _sp.setString(_kRefreshToken, token);

  DateTime? get lastSyncAt {
    final ms = _sp.getInt(_kLastAt);
    return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
  }

  Future<void> saveLastSyncAt(DateTime at) =>
      _sp.setInt(_kLastAt, at.millisecondsSinceEpoch);

  /// Dấu vân tay của gói dữ liệu **lần cuối đẩy lên thành công**.
  ///
  /// Đây là thứ giữ cho app nằm trong hạn mức miễn phí: không có nó thì mỗi lần
  /// mở app là một lượt ghi, dù chẳng đổi gì.
  String? get fingerprint => _sp.getString(_kFingerprint);

  Future<void> saveFingerprint(String value) =>
      _sp.setString(_kFingerprint, value);

  /// Tên máy hiện trong UI ("đồng bộ lần cuối từ ..."). Sinh một lần rồi giữ,
  /// có đuôi ngẫu nhiên để hai máy cùng hệ điều hành không trùng tên.
  String get deviceName {
    final saved = _sp.getString(_kDevice);
    if (saved != null && saved.isNotEmpty) return saved;
    final rng = Random.secure();
    final suffix = List.generate(
      4,
      (_) => SyncCode.alphabet[rng.nextInt(SyncCode.alphabet.length)],
    ).join();
    final name = '${_platformName()}-$suffix';
    _sp.setString(_kDevice, name); // ghi nền, đọc lần sau là có
    return name;
  }

  static String _platformName() {
    try {
      if (Platform.isAndroid) return 'Android';
      if (Platform.isIOS) return 'iPhone';
      if (Platform.isWindows) return 'Windows';
      if (Platform.isMacOS) return 'Mac';
      if (Platform.isLinux) return 'Linux';
    } catch (_) {
      // Nền tảng lạ (hoặc test) -> tên chung, không đáng để hỏng cả luồng.
    }
    return 'Máy';
  }

  /// Tắt đồng bộ: quên sạch mã, phiên và dấu vết. Dữ liệu đọc trên máy **không**
  /// bị đụng tới — tắt đồng bộ không phải là xoá phim trong danh sách.
  Future<void> clear() async {
    await _sp.remove(_kCode);
    await _sp.remove(_kRefreshToken);
    await _sp.remove(_kLastAt);
    await _sp.remove(_kFingerprint);
  }
}
