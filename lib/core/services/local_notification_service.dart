import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../constants/app_colors.dart';

/// Pop-up notifikasi sistem (heads-up) saat aplikasi sedang dibuka.
///
/// Saat aplikasi tertutup/di latar belakang, pop-up ditampilkan Android dari
/// push FCM. Saat aplikasi dibuka, Android tidak menampilkan push FCM, jadi
/// notifikasi baru dari server ditampilkan lewat service ini.
class LocalNotificationService {
  LocalNotificationService._();

  static final LocalNotificationService instance = LocalNotificationService._();

  /// Harus sama dengan kanal di MainActivity dan `channel_id` dari server.
  static const _channelId = 'smart_school';
  static const _channelName = 'Notifikasi Sekolah';

  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;

  /// [onTap] dipanggil saat pop-up diketuk, dengan `payload` dari [show].
  Future<void> init({void Function(String? payload)? onTap}) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      await _plugin.initialize(
        settings: const InitializationSettings(android: AndroidInitializationSettings('ic_notification')),
        onDidReceiveNotificationResponse: (response) => onTap?.call(response.payload),
      );
      _ready = true;
    } catch (e) {
      debugPrint('Pop-up notifikasi nonaktif: $e');
    }
  }

  /// Android 13+: minta izin menampilkan notifikasi (sekali; berikutnya diam).
  Future<void> requestPermission() async {
    if (!_ready) return;
    await _plugin
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
        ?.requestNotificationsPermission();
  }

  Future<void> show({required int id, required String title, required String body, String? payload}) async {
    if (!_ready) return;
    await _plugin.show(
      id: id,
      title: title,
      body: body,
      payload: payload,
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          _channelId,
          _channelName,
          importance: Importance.high,
          priority: Priority.high,
          color: AppColors.brandBlue,
          styleInformation: BigTextStyleInformation(''),
        ),
      ),
    );
  }
}
