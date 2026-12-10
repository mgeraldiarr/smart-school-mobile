import 'package:flutter/widgets.dart';

import '../questions/screens/question_thread_screen.dart';

/// Tab tujuan saat notifikasi diketuk. Nama mengikuti isi layar, bukan
/// posisi tab, karena urutan tab guru dan wali berbeda.
enum NotificationDestination { attendance, schedule, grades, profile, question }

/// Permintaan membuka tujuan notifikasi. [studentId] diisi untuk wali dengan
/// beberapa anak, agar anak yang bersangkutan ikut dipilih.
@immutable
class NotificationOpen {
  final NotificationDestination destination;
  final int? studentId;

  /// Percakapan Tanya Guru yang dibuka; hanya untuk [NotificationDestination.question].
  final int? questionId;

  const NotificationOpen(this.destination, {this.studentId, this.questionId});
}

/// Penghubung antara notifikasi (pusat notifikasi, pop-up, push FCM) dan
/// kerangka tab guru/wali.
///
/// Permintaan disimpan di [pending] sampai kerangka tab mengambilnya dengan
/// [take]. Jadi ketukan push saat aplikasi masih tertutup tidak hilang:
/// kerangka tab mengambilnya begitu tampil setelah login.
class NotificationRouter {
  NotificationRouter._();

  static final pending = ValueNotifier<NotificationOpen?>(null);

  /// Tujuan dari `type` dan `data` notifikasi (kontrak API §5).
  /// Null bila jenisnya tidak punya halaman tujuan.
  static NotificationOpen? resolve(String type, Map<String, dynamic> data) {
    final destination = switch (type) {
      'student_attendance' || 'student_absent' => NotificationDestination.attendance,
      'grade_posted' || 'grade_updated' => NotificationDestination.grades,
      'schedule_changed' ||
      'schedule_exception' ||
      'substitute_assigned' ||
      'teacher_substituted' => NotificationDestination.schedule,
      'homeroom_assigned' => NotificationDestination.profile,
      'question_message' => NotificationDestination.question,
      _ => null,
    };
    if (destination == null) return null;
    final questionId = int.tryParse('${data['question_id'] ?? ''}');
    if (destination == NotificationDestination.question && questionId == null) return null;
    return NotificationOpen(
      destination,
      studentId: int.tryParse('${data['student_id'] ?? ''}'),
      questionId: questionId,
    );
  }

  /// Minta kerangka tab membuka tujuan notifikasi ini. Mengembalikan false
  /// bila tidak ada tujuan.
  static bool open(String type, Map<String, dynamic> data) {
    final request = resolve(type, data);
    if (request == null) return false;
    pending.value = request;
    return true;
  }

  /// Dipanggil kerangka tab: ambil permintaan lalu kosongkan.
  static NotificationOpen? take() {
    final request = pending.value;
    pending.value = null;
    return request;
  }
}

/// Dipasang di kerangka tab guru/wali: saat ada permintaan dari
/// [NotificationRouter], layar di atas kerangka (mis. pusat notifikasi)
/// ditutup lalu tab tujuan dipilih.
mixin NotificationTabs<T extends StatefulWidget> on State<T> {
  /// Indeks tab untuk tujuan ini; null bila peran ini tidak punya tabnya.
  int? tabFor(NotificationDestination destination);

  /// Pindah ke tab [index].
  void selectTab(int index);

  /// Buka percakapan Tanya Guru di atas kerangka tab.
  void openQuestion(int id) => Navigator.of(context).push(QuestionThreadScreen.route(id));

  /// Tambahan per peran, mis. wali memilih anak yang bersangkutan.
  void onNotificationOpen(NotificationOpen request) {}

  @override
  void initState() {
    super.initState();
    NotificationRouter.pending.addListener(_handle);
    // Permintaan yang datang sebelum kerangka ini tampil (push saat aplikasi tertutup).
    WidgetsBinding.instance.addPostFrameCallback((_) => _handle());
  }

  @override
  void dispose() {
    NotificationRouter.pending.removeListener(_handle);
    super.dispose();
  }

  void _handle() {
    if (!mounted || NotificationRouter.pending.value == null) return;
    final request = NotificationRouter.take()!;
    final tab = tabFor(request.destination);
    final questionId = request.questionId;
    if (tab == null && questionId == null) return;
    final self = ModalRoute.of(context);
    Navigator.of(context).popUntil((route) => route == self || self == null);
    onNotificationOpen(request);
    if (tab != null) selectTab(tab);
    if (questionId != null) openQuestion(questionId);
  }
}
