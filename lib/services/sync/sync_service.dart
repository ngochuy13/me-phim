import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';

import '../../config.dart';
import '../backup.dart';
import '../firebase_auth_rest.dart';
import '../prefs.dart';
import 'firestore_doc.dart';
import 'sync_code.dart';
import 'sync_crypto.dart';
import 'sync_store.dart';

/// Đồng bộ đang ở đâu — để UI biết vẽ gì.
enum SyncPhase {
  /// Chưa bật (chưa có mã đồng bộ).
  off,

  /// Đã bật, đang rảnh.
  idle,

  /// Đang kéo/đẩy.
  running,

  /// Lượt gần nhất hỏng; [SyncStatus.message] nói vì sao.
  error,
}

/// Ảnh chụp trạng thái đồng bộ cho UI.
class SyncStatus {
  final SyncPhase phase;

  /// Câu tiếng Việt hiện dưới nút — rỗng khi không có gì đáng nói.
  final String message;

  final DateTime? lastSyncAt;

  const SyncStatus({required this.phase, this.message = '', this.lastSyncAt});

  bool get busy => phase == SyncPhase.running;
}

/// Kết quả một lượt đồng bộ, cho nơi gọi báo lại người dùng.
class SyncResult {
  /// Những gì kéo về được trộn vào máy này.
  final BackupReport pulled;

  /// Có đẩy dữ liệu lên không (không có gì mới thì bỏ qua cho đỡ tốn hạn mức).
  final bool pushed;

  const SyncResult({required this.pulled, required this.pushed});

  static const nothing = SyncResult(
    pulled: BackupReport(
      watching: 0,
      episodes: 0,
      skippedSources: 0,
      settingsRestored: false,
    ),
    pushed: false,
  );

  String get summary {
    if (!pulled.isEmpty) return pulled.summary;
    return pushed ? 'Đã đẩy dữ liệu máy này lên.' : 'Mọi máy đã khớp nhau.';
  }
}

/// Đồng bộ dữ liệu xem giữa nhiều máy **không cần backend riêng**: dùng thẳng
/// Firestore REST làm hộp thư, mọi thứ ghi lên đều đã mã hoá bằng mã đồng bộ.
///
/// Một lượt luôn là **kéo -> trộn -> đẩy**, và cả ba bước đều dựa trên
/// [BackupService] — đúng bộ trộn đã có của luồng sao lưu file. Nhờ trộn có
/// tính "chỉ tiến, không lùi" và lặp lại bao nhiêu lần cũng cho cùng kết quả
/// nên không cần transaction, không cần khoá: hai máy ghi đè lên nhau kiểu gì
/// thì vòng sau cũng hội tụ về hợp của cả hai.
///
/// Singleton vì nơi kích hoạt nằm rải rác (xem xong một tập, app quay lại
/// foreground, bấm nút trong tab "Đang xem") trong khi trạng thái thì chỉ có
/// một.
class SyncService {
  SyncService._();
  static final SyncService instance = SyncService._();

  /// Xem xong một tập chưa đẩy ngay — gom lại rồi mới gửi. Người ta xem liên
  /// tục hàng chục tập, đẩy từng tập là đốt sạch 20k lượt ghi/ngày của gói miễn
  /// phí mà chẳng được gì.
  static const debounce = Duration(seconds: 25);

  /// idToken sống 1 giờ; làm mới sớm 5 phút cho khỏi trượt vào lúc hết hạn.
  static const _tokenLife = Duration(minutes: 55);

  Prefs? _prefs;
  FirebaseAuthRest? _auth;
  FirestoreDoc? _firestore;

  Timer? _timer;
  Future<SyncResult>? _inFlight;
  String? _idToken;
  DateTime? _tokenAt;

  /// UI nghe cái này để vẽ trạng thái.
  final status = ValueNotifier<SyncStatus>(
    const SyncStatus(phase: SyncPhase.off),
  );

  /// Nối service vào app. Gọi một lần lúc khởi động; [auth]/[firestore] chỉ để
  /// test tiêm bản giả.
  void configure({
    required Prefs prefs,
    FirebaseAuthRest? auth,
    FirestoreDoc? firestore,
  }) {
    _prefs = prefs;
    _auth = auth ?? FirebaseAuthRest(apiKey: AppConfig.syncApiKey);
    _firestore = firestore ?? FirestoreDoc();
    _idToken = null;
    _tokenAt = null;
    _emitIdle();
  }

  SyncStore? get _store => _prefs?.sync;

  /// Mã đang dùng; `null` là chưa bật.
  SyncCode? get code => _store?.code;

  bool get enabled => code != null;

  // ---------------- Bật / tắt ----------------

  /// Bật đồng bộ với [code] rồi chạy ngay một lượt.
  ///
  /// Máy đầu tiên thì [SyncCode.generate] rồi đưa mã sang máy sau; máy sau gõ
  /// lại đúng mã đó. Không có bước "đăng ký" nào cả — mã chính là danh tính.
  Future<SyncResult> enableWith(SyncCode code) async {
    final store = _store;
    if (store == null) throw StateError('SyncService chưa được configure()');
    await store.saveCode(code);
    _emitIdle();
    return syncNow();
  }

  /// Tắt đồng bộ trên **máy này**. Document trên Firestore vẫn còn (máy khác
  /// đang dùng); muốn xoá hẳn thì xoá trong Firebase Console.
  Future<void> disable() async {
    _timer?.cancel();
    _timer = null;
    _idToken = null;
    _tokenAt = null;
    await _store?.clear();
    status.value = const SyncStatus(phase: SyncPhase.off);
  }

  // ---------------- Chạy ----------------

  /// Hẹn một lượt đồng bộ sau [debounce]. Gọi bao nhiêu lần cũng chỉ tốn một
  /// lượt — mỗi lần gọi đẩy lùi hẹn giờ.
  void schedule() {
    if (!enabled) return;
    _timer?.cancel();
    _timer = Timer(debounce, () {
      // Đồng bộ nền: hỏng thì im lặng, lần sau chạy lại. Trạng thái lỗi đã nằm
      // trong [status] cho ai đang mở tab "Đang xem" nhìn thấy.
      unawaited(syncNow().catchError((_) => SyncResult.nothing));
    });
  }

  /// Chạy một lượt ngay. Hai lời gọi chồng nhau dùng chung một lượt thay vì
  /// chạy song song — song song thì chúng đọc rồi ghi đè lẫn nhau.
  Future<SyncResult> syncNow() {
    final existing = _inFlight;
    if (existing != null) return existing;
    final run = _run();
    _inFlight = run;
    return run.whenComplete(() => _inFlight = null);
  }

  Future<SyncResult> _run() async {
    _timer?.cancel();
    _timer = null;

    final prefs = _prefs;
    final store = _store;
    final code = store?.code;
    if (prefs == null || store == null || code == null) {
      throw const SyncNetworkException('Chưa bật đồng bộ trên máy này.');
    }

    status.value = SyncStatus(
      phase: SyncPhase.running,
      message: 'Đang đồng bộ...',
      lastSyncAt: store.lastSyncAt,
    );

    try {
      final backup = BackupService(prefs);
      final key = code.keyBytes;
      final docId = code.docId;

      // 1) Kéo về và trộn. Trộn trước rồi mới đẩy -> cái đẩy lên là *hợp* của
      //    hai bên, nên máy kia không bao giờ bị mất phần của nó.
      final remote = await _withToken(
        (token) => _firestore!.get(docId, idToken: token),
      );
      var pulled = SyncResult.nothing.pulled;
      if (remote != null && remote.blob.isNotEmpty) {
        final data = BackupService.decode(SyncCrypto.open(remote.blob, key));
        // restoreSettings: false — nguồn đang dùng, bộ lọc, tốc độ phát là
        // chuyện riêng từng máy (điện thoại với máy bàn khác nhau xa); đồng bộ
        // lo danh sách đang xem, chỗ xem dở, và **danh sách nguồn đã ẩn** (site
        // chết là chết ở mọi máy — xem BackupService.import).
        pulled = await backup.import(data);
      }

      // 2) Đẩy lên nếu khác lần đẩy trước.
      final payload = backup.export();
      final fingerprint = _fingerprint(payload);
      final pushed = remote == null || fingerprint != store.fingerprint;
      if (pushed) {
        await _withToken(
          (token) => _firestore!.put(
            docId,
            idToken: token,
            blob: SyncCrypto.seal(jsonEncode(payload), key),
            updatedAt: DateTime.now().millisecondsSinceEpoch,
            device: store.deviceName,
          ),
        );
        await store.saveFingerprint(fingerprint);
      }

      await store.saveLastSyncAt(DateTime.now());
      _emitIdle();
      return SyncResult(pulled: pulled, pushed: pushed);
    } catch (e) {
      status.value = SyncStatus(
        phase: SyncPhase.error,
        message: describe(e),
        lastSyncAt: store.lastSyncAt,
      );
      rethrow;
    }
  }

  // ---------------- Phiên Firebase ----------------

  /// Chạy [call] với idToken còn hạn, và **thử lại đúng một lần** nếu server
  /// bảo token hết hạn: máy ngủ lâu hay đồng hồ lệch là gặp ngay, mà bắt người
  /// dùng bấm lại thì vô duyên.
  Future<T> _withToken<T>(Future<T> Function(String token) call) async {
    try {
      return await call(await _token());
    } on SyncAuthException {
      _idToken = null;
      _tokenAt = null;
      return call(await _token());
    }
  }

  Future<String> _token() async {
    final cached = _idToken;
    final at = _tokenAt;
    if (cached != null &&
        at != null &&
        DateTime.now().difference(at) < _tokenLife) {
      return cached;
    }
    final store = _store!;
    final auth = _auth!;
    final saved = store.refreshToken;
    FirebaseSession session;
    if (saved != null && saved.isNotEmpty) {
      try {
        session = await auth.refresh(saved);
      } on FirebaseAuthException {
        // Refresh token chết (bị thu hồi, hoặc user ẩn danh đã bị dọn) -> lập
        // user mới. Dữ liệu không mất: nó nằm ở document theo mã đồng bộ chứ
        // không gắn với user nào.
        session = await auth.signInAnonymously();
      }
    } else {
      session = await auth.signInAnonymously();
    }
    if (session.idToken.isEmpty) {
      throw const SyncNetworkException('Máy chủ xác thực không trả về phiên.');
    }
    if (session.refreshToken.isNotEmpty) {
      await store.saveRefreshToken(session.refreshToken);
    }
    _idToken = session.idToken;
    _tokenAt = DateTime.now();
    return session.idToken;
  }

  // ---------------- Vặt ----------------

  /// Vân tay của gói dữ liệu, **bỏ `exportedAt`** ra ngoài: trường đó đổi mỗi
  /// lần gọi, để nguyên thì vân tay không bao giờ trùng và app sẽ ghi Firestore
  /// mỗi lần mở — đúng cái mà vân tay sinh ra để tránh.
  static String _fingerprint(Map<String, dynamic> payload) {
    final copy = Map<String, dynamic>.from(payload)..remove('exportedAt');
    return sha256.convert(utf8.encode(jsonEncode(copy))).toString();
  }

  void _emitIdle() {
    final store = _store;
    status.value = SyncStatus(
      phase: store?.code == null ? SyncPhase.off : SyncPhase.idle,
      lastSyncAt: store?.lastSyncAt,
    );
  }

  /// Đổi một lỗi bất kỳ thành câu tiếng Việt hiện được cho người dùng.
  static String describe(Object e) {
    if (e is SyncNetworkException) return e.message;
    if (e is SyncCryptoException) return e.message;
    if (e is SyncCodeException) return e.message;
    if (e is FirebaseAuthException) return e.message;
    if (e is BackupFormatException) return e.message;
    return 'Đồng bộ thất bại. Thử lại sau.';
  }

  @visibleForTesting
  void resetForTest() {
    _timer?.cancel();
    _timer = null;
    _inFlight = null;
    _idToken = null;
    _tokenAt = null;
    _prefs = null;
    _auth = null;
    _firestore = null;
    status.value = const SyncStatus(phase: SyncPhase.off);
  }
}
