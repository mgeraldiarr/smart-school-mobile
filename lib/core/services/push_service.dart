import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import '../constants/api_constants.dart';
import '../network/api_service.dart';

/// Push notification (FCM, kontrak API §5).
///
/// Firebase hanya aktif bila `android/app/google-services.json` dipasang.
/// Tanpa file itu semua method di sini tidak melakukan apa-apa, jadi aplikasi
/// tetap jalan dan notifikasi tetap diambil lewat GET /notifications.
///
/// Alur: [register] setelah login → token dikirim ke server; [unregister]
/// sebelum logout → token dihapus dari server dan perangkat.
class PushService {
  PushService._(this._api);

  static final PushService instance = PushService._(ApiService());

  /// Untuk tes: tanpa Firebase, hanya memakai [api].
  @visibleForTesting
  factory PushService.forTesting(ApiService api) => PushService._(api);

  final ApiService _api;
  bool _available = false;
  String? _token;
  StreamSubscription<String>? _refreshSub;
  final _foreground = StreamController<RemoteMessage>.broadcast();
  final _opened = StreamController<RemoteMessage>.broadcast();

  bool get isAvailable => _available;

  /// Pesan yang datang saat aplikasi sedang dibuka (sistem tidak menampilkannya).
  Stream<RemoteMessage> get foregroundMessages => _foreground.stream;

  /// Pengguna mengetuk notifikasi di HP sehingga aplikasi kembali dari latar belakang.
  Stream<RemoteMessage> get openedMessages => _opened.stream;

  RemoteMessage? _initial;

  /// Push yang diketuk saat aplikasi tertutup sehingga aplikasi dijalankan.
  /// Hanya dikembalikan sekali.
  RemoteMessage? takeInitialMessage() {
    final message = _initial;
    _initial = null;
    return message;
  }

  /// Dipanggil sekali di `main()`. Gagal (belum ada konfigurasi Firebase) = push mati.
  Future<void> init() async {
    if (kIsWeb) return;
    try {
      await Firebase.initializeApp();
      _available = true;
    } catch (e) {
      debugPrint('Push nonaktif: Firebase belum dikonfigurasi ($e)');
      return;
    }
    FirebaseMessaging.onMessage.listen(_foreground.add);
    FirebaseMessaging.onMessageOpenedApp.listen(_opened.add);
    // Disimpan, bukan dikirim ke stream: saat ini belum ada widget yang mendengarkan.
    _initial = await FirebaseMessaging.instance.getInitialMessage();
  }

  /// Meminta izin notifikasi lalu mendaftarkan token HP ini ke akun yang login.
  /// Tidak pernah melempar error: push hanya pelengkap.
  Future<void> register() async {
    if (!_available) return;
    try {
      final messaging = FirebaseMessaging.instance;
      await messaging.requestPermission(); // Android 13+: dialog izin notifikasi.
      // getToken/onTokenRefresh/deleteToken ditandai usang di firebase_messaging 17
      // (diganti ID instalasi lewat register/onRegistered). Server kita mengirim
      // lewat FCM HTTP v1 `message.token`, yang tetap memakai token FCM ini.
      // ignore: deprecated_member_use
      final token = await messaging.getToken();
      if (token != null) await sendToken(token);
      await _refreshSub?.cancel();
      // ignore: deprecated_member_use
      _refreshSub = messaging.onTokenRefresh.listen((t) => sendToken(t));
    } catch (e) {
      debugPrint('Gagal mendaftarkan push: $e');
    }
  }

  /// Mengirim token ke server (juga dipakai saat token diperbarui Firebase).
  Future<void> sendToken(String token) async {
    _token = token;
    try {
      await _api.post(ApiConstants.deviceToken, data: {'token': token, 'platform': 'android'});
    } catch (e) {
      debugPrint('Gagal mengirim token push: $e');
    }
  }

  /// Sebelum logout (token login masih berlaku): HP ini berhenti menerima push akun ini.
  Future<void> unregister() async {
    await _refreshSub?.cancel();
    _refreshSub = null;
    final token = _token;
    _token = null;
    if (token != null) {
      try {
        await _api.delete(ApiConstants.deviceToken, data: {'token': token});
      } catch (_) {}
    }
    if (_available) {
      try {
        // ignore: deprecated_member_use
        await FirebaseMessaging.instance.deleteToken();
      } catch (_) {}
    }
  }
}
