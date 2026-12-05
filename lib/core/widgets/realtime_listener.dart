import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../features/auth/providers/auth_provider.dart';
import '../../features/notifications/models/app_notification.dart';
import '../../features/notifications/providers/notification_provider.dart';
import '../../features/parent/providers/parent_provider.dart';
import '../../features/teacher/providers/teacher_provider.dart';
import '../services/local_notification_service.dart';
import '../services/push_service.dart';

/// Membuat aplikasi terasa realtime tanpa tarik-untuk-refresh:
/// - selama aplikasi dibuka, notifikasi baru dicek tiap [interval], seketika
///   saat push FCM masuk, dan saat aplikasi kembali dibuka;
/// - notifikasi baru tampil sebagai pop-up sistem (heads-up);
/// - layar yang terkait (presensi, nilai, jadwal) dimuat ulang diam-diam.
///
/// Saat aplikasi tertutup, pop-up datang dari push FCM (butuh Firebase).
class RealtimeListener extends StatefulWidget {
  final Widget child;
  final Duration interval;

  const RealtimeListener({super.key, required this.child, this.interval = const Duration(seconds: 20)});

  /// Dipasang di MaterialApp agar pesan bisa tampil dari luar Scaffold.
  static final messengerKey = GlobalKey<ScaffoldMessengerState>();

  @override
  State<RealtimeListener> createState() => _RealtimeListenerState();
}

class _RealtimeListenerState extends State<RealtimeListener> with WidgetsBindingObserver {
  final _subs = <StreamSubscription<Object?>>[];
  Timer? _timer;
  bool _active = true; // Aplikasi sedang di layar (bukan latar belakang).
  String? _role;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final push = PushService.instance;
    _subs
      ..add(push.foregroundMessages.listen((_) => _sync()))
      ..add(push.openedMessages.listen((_) => _sync(popup: false)));
    LocalNotificationService.instance.init();
    _timer = Timer.periodic(widget.interval, (_) => _sync());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Login/logout: mulai patokan baru dan minta izin pop-up untuk guru/wali.
    final role = context.watch<AuthProvider>().userRole;
    if (role != _role) {
      _role = role;
      if (_watched) {
        LocalNotificationService.instance.requestPermission();
        _sync(popup: false);
      }
    }
  }

  bool get _watched => _role == 'teacher' || _role == 'parent';

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _active = state == AppLifecycleState.resumed;
    // Kembali ke aplikasi: ambil yang terlewat. Pop-up tidak perlu karena
    // notifikasinya sudah muncul dari FCM saat aplikasi di latar belakang.
    if (_active) _sync(popup: false);
  }

  Future<void> _sync({bool popup = true}) async {
    if (!mounted || !_active || !_watched) return;
    final fresh = await context.read<NotificationProvider>().sync();
    if (!mounted || fresh.isEmpty) return;
    if (popup) {
      // Paling lama dulu, supaya urutan di laci notifikasi benar.
      for (final n in fresh.reversed.take(5)) {
        LocalNotificationService.instance.show(id: n.id, title: n.title, body: n.body);
      }
    }
    _reloadAffected(fresh);
  }

  /// Muat ulang data layar sesuai jenis notifikasi baru (tanpa spinner penuh).
  void _reloadAffected(List<AppNotification> fresh) {
    final types = fresh.map((n) => n.type).toSet();
    bool any(Set<String> t) => types.any(t.contains);

    if (_role == 'parent') {
      final parent = context.read<ParentProvider>();
      if (any({'student_attendance', 'student_absent', 'teacher_substituted', 'schedule_exception'})) {
        parent.loadToday();
        parent.loadRecap();
      }
      if (any({'grade_posted', 'grade_updated'})) parent.loadGrades();
      if (any({'schedule_exception'}) && parent.schedule != null) parent.loadSchedule();
    } else if (_role == 'teacher') {
      final teacher = context.read<TeacherProvider>();
      if (any({'schedule_changed', 'substitute_assigned', 'schedule_exception'})) {
        teacher.loadTodaySchedules();
        teacher.loadWeekSchedules();
      }
      if (any({'homeroom_assigned', 'schedule_changed'})) teacher.loadProfileSummary();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    for (final s in _subs) {
      s.cancel();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
