import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:provider/provider.dart';

import '../../features/auth/providers/auth_provider.dart';
import '../../features/notifications/models/app_notification.dart';
import '../../features/notifications/notification_router.dart';
import '../../features/notifications/providers/notification_provider.dart';
import '../../features/parent/providers/parent_provider.dart';
import '../../features/questions/providers/question_provider.dart';
import '../../features/teacher/providers/teacher_provider.dart';
import '../services/local_notification_service.dart';
import '../services/push_service.dart';

/// Membuat aplikasi terasa realtime tanpa tarik-untuk-refresh:
/// - selama aplikasi dibuka, notifikasi baru dicek tiap [interval], seketika
///   saat push FCM masuk, dan saat aplikasi kembali dibuka;
/// - notifikasi baru tampil sebagai pop-up sistem (heads-up);
/// - layar yang terkait (presensi, nilai, jadwal) dimuat ulang diam-diam;
/// - pop-up atau push yang diketuk membuka tab terkait ([NotificationRouter]).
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
      ..add(push.openedMessages.listen(_openPush));
    LocalNotificationService.instance.init(onTap: _openPopup);
    final initial = push.takeInitialMessage();
    if (initial != null) _openPush(initial);
    _timer = Timer.periodic(widget.interval, (_) => _sync());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Login/logout: mulai patokan baru dan minta izin pop-up untuk guru/wali.
    // Selama wajib ganti sandi awal, server menolak notifikasi: belum dipantau.
    final auth = context.watch<AuthProvider>();
    final role = auth.mustChangePassword ? null : auth.userRole;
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
      final openQuestion = context.read<QuestionProvider>().openId;
      // Paling lama dulu, supaya urutan di laci notifikasi benar.
      for (final n in fresh.reversed.take(5)) {
        // Percakapannya sedang dibaca: pesan langsung muncul di layar itu.
        if (openQuestion != null && '${n.data['question_id']}' == '$openQuestion') continue;
        LocalNotificationService.instance.show(
          id: n.id,
          title: n.title,
          body: n.body,
          payload: jsonEncode({'id': n.id, 'type': n.type, 'data': n.data}),
        );
      }
    }
    _reloadAffected(fresh);
  }

  /// Push FCM diketuk: buka tab terkait, lalu tandai dibaca setelah daftar terbaru masuk.
  Future<void> _openPush(RemoteMessage message) async {
    final data = Map<String, dynamic>.from(message.data);
    await _openAndMarkRead(int.tryParse('${data['notification_id'] ?? ''}'), '${data['type'] ?? ''}', data);
  }

  /// Pop-up lokal diketuk. Payload dibuat di [_sync].
  void _openPopup(String? payload) {
    if (payload == null) return;
    try {
      final json = jsonDecode(payload) as Map<String, dynamic>;
      _openAndMarkRead(
        (json['id'] as num?)?.toInt(),
        json['type']?.toString() ?? '',
        Map<String, dynamic>.from(json['data'] as Map? ?? const {}),
      );
    } catch (_) {
      // Payload rusak: abaikan, pengguna tetap bisa membuka pusat notifikasi.
    }
  }

  Future<void> _openAndMarkRead(int? id, String type, Map<String, dynamic> data) async {
    NotificationRouter.open(type, data);
    await _sync(popup: false);
    if (!mounted || id == null) return;
    await context.read<NotificationProvider>().markReadById(id);
  }

  /// Muat ulang data layar sesuai jenis notifikasi baru (tanpa spinner penuh).
  void _reloadAffected(List<AppNotification> fresh) {
    final types = fresh.map((n) => n.type).toSet();
    bool any(Set<String> t) => types.any(t.contains);

    if (any({'question_message'})) context.read<QuestionProvider>().onNewMessage();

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
