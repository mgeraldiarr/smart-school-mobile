import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../features/auth/providers/auth_provider.dart';
import '../../features/notifications/providers/notification_provider.dart';
import '../services/push_service.dart';

/// Menyambungkan push FCM ke aplikasi yang sedang terbuka:
/// - pesan datang saat aplikasi dibuka: daftar notifikasi & badge disegarkan,
///   lalu judulnya tampil sebagai SnackBar (sistem tidak menampilkannya);
/// - notifikasi di HP diketuk: daftar notifikasi disegarkan.
class PushListener extends StatefulWidget {
  final Widget child;

  const PushListener({super.key, required this.child});

  /// Dipasang di MaterialApp agar SnackBar bisa tampil dari luar Scaffold.
  static final messengerKey = GlobalKey<ScaffoldMessengerState>();

  @override
  State<PushListener> createState() => _PushListenerState();
}

class _PushListenerState extends State<PushListener> {
  final _subs = <StreamSubscription<RemoteMessage>>[];

  @override
  void initState() {
    super.initState();
    final push = PushService.instance;
    _subs
      ..add(push.foregroundMessages.listen(_onForeground))
      ..add(push.openedMessages.listen((_) => _refresh()));
  }

  void _onForeground(RemoteMessage message) {
    _refresh();
    final title = message.notification?.title;
    final body = message.notification?.body;
    if (title == null && body == null) return;
    PushListener.messengerKey.currentState?.showSnackBar(
      SnackBar(
        content: Text([?title, ?body].join('\n'), maxLines: 3, overflow: TextOverflow.ellipsis),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 4),
      ),
    );
  }

  void _refresh() {
    if (!mounted) return;
    final role = context.read<AuthProvider>().userRole;
    if (role == 'teacher' || role == 'parent') context.read<NotificationProvider>().refresh();
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
