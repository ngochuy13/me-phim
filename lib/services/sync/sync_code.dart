import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// Mã đồng bộ — **thứ duy nhất** nối các máy của cùng một người lại với nhau.
///
/// Không có máy chủ riêng thì cũng không có "tài khoản của tôi": Firestore chỉ
/// biết có một đống document và ai đăng nhập (kể cả ẩn danh) cũng đọc được nếu
/// biết đúng tên. Nên mã này phải gánh cả hai việc:
///
/// 1. **Chỉ chỗ** — băm ra [docId], tên document trên Firestore.
/// 2. **Giữ kín** — băm ra [keyBytes], khoá AES-256 mã hoá nội dung.
///
/// Tiền tố băm còn **riêng cho từng app**: cùng một mã ở app khác ra
/// một docId khác, nên hai app dùng chung project Firebase vẫn không
/// đọc được dữ liệu của nhau.
///
/// Hai lần băm dùng **tiền tố khác nhau** ([_docDomain] / [_keyDomain]): docId
/// bay lên mạng trong URL, nếu nó chính là khoá thì coi như gửi kèm chìa. Tách
/// vùng ra thì biết docId vẫn không suy ngược được khoá.
///
/// 20 ký tự base32 = **100 bit**. Kể cả khi ai đó đoán bừa tên document với tốc
/// độ hàng triệu lần/giây thì vẫn còn xa hơn tuổi vũ trụ; mà có đoán trúng thì
/// cũng chỉ được một cục base64 không mở nổi.
///
/// Bảng chữ [alphabet] là **Crockford base32**: bỏ `I`, `L`, `O`, `U` để đọc
/// qua điện thoại hay chép tay không nhầm `0`/`O`, `1`/`I`/`l`. [parse] còn tự
/// sửa hộ mấy ký tự đó thay vì bắt gõ lại.
class SyncCode {
  const SyncCode._(this.normalized);

  /// Mã đã chuẩn hoá: 20 ký tự, in hoa, không dấu gạch.
  final String normalized;

  static const alphabet = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';
  static const length = 20;
  static const _groupSize = 4;

  static const _docDomain = 'mephim.sync.doc.v1';
  static const _keyDomain = 'mephim.sync.key.v1';

  /// Sinh mã mới bằng [Random.secure] — **không** dùng `Random()` thường:
  /// mã đoán được là dữ liệu của người ta lộ.
  factory SyncCode.generate() {
    final rng = Random.secure();
    final buffer = StringBuffer();
    for (var i = 0; i < length; i++) {
      buffer.write(alphabet[rng.nextInt(alphabet.length)]);
    }
    return SyncCode._(buffer.toString());
  }

  /// Đọc mã người dùng gõ vào. Ném [SyncCodeException] kèm lời giải thích tiếng
  /// Việt nếu sai — nơi gọi hiện thẳng lên UI.
  factory SyncCode.parse(String raw) {
    final cleaned = _clean(raw);
    if (cleaned.length != length) {
      throw SyncCodeException(
        'Mã đồng bộ phải có $length ký tự (đang có ${cleaned.length}).',
      );
    }
    for (final ch in cleaned.split('')) {
      if (!alphabet.contains(ch)) {
        throw SyncCodeException('Mã có ký tự không hợp lệ: "$ch".');
      }
    }
    return SyncCode._(cleaned);
  }

  /// Như [parse] nhưng trả `null` thay vì ném — hợp cho việc bật/tắt nút "Lưu"
  /// theo từng ký tự đang gõ.
  static SyncCode? tryParse(String raw) {
    try {
      return SyncCode.parse(raw);
    } on SyncCodeException {
      return null;
    }
  }

  /// Chuẩn hoá đầu vào: bỏ khoảng trắng/gạch, in hoa, và sửa hộ các ký tự dễ
  /// nhìn nhầm theo đúng quy ước Crockford.
  static String _clean(String raw) {
    final buffer = StringBuffer();
    for (final ch in raw.toUpperCase().split('')) {
      switch (ch) {
        case 'O':
          buffer.write('0');
        case 'I':
        case 'L':
          buffer.write('1');
        default:
          if (RegExp(r'[0-9A-Z]').hasMatch(ch)) buffer.write(ch);
      }
    }
    return buffer.toString();
  }

  /// Dạng hiện cho người đọc: `XXXX-XXXX-XXXX-XXXX-XXXX`.
  String get pretty {
    final groups = <String>[];
    for (var i = 0; i < normalized.length; i += _groupSize) {
      groups.add(
        normalized.substring(i, min(i + _groupSize, normalized.length)),
      );
    }
    return groups.join('-');
  }

  /// Tên document trên Firestore (32 ký tự hex — Rules kiểm đúng độ dài này).
  String get docId => _digest(_docDomain).toString().substring(0, 32);

  /// Khoá AES-256 (32 byte) dùng cho [SyncCrypto].
  Uint8List get keyBytes => Uint8List.fromList(_digest(_keyDomain).bytes);

  Digest _digest(String domain) =>
      sha256.convert(utf8.encode('$domain|$normalized'));

  @override
  String toString() => pretty;

  @override
  bool operator ==(Object other) =>
      other is SyncCode && other.normalized == normalized;

  @override
  int get hashCode => normalized.hashCode;
}

/// Mã đồng bộ không hợp lệ — [message] đã là tiếng Việt cho người dùng.
class SyncCodeException implements Exception {
  final String message;
  const SyncCodeException(this.message);
  @override
  String toString() => message;
}
