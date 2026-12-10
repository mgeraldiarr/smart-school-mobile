import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../teacher/models/teacher_schedule.dart' show LessonCancellation;

/// Status presensi siswa, sama dengan enum resmi backend (kontrak API §1).
/// `Belum_Absen` hanya muncul di respons dan tidak pernah dikirim.
enum AttendanceStatus {
  hadir('Hadir', 'Hadir', AppColors.successText),
  sakit('Sakit', 'Sakit', AppColors.sickPurple),
  izin('Izin', 'Izin', AppColors.permitOrange),
  alpa('Alpa', 'Alpa', AppColors.dangerText),
  belumAbsen('Belum_Absen', 'Belum Absen', AppColors.textMuted);

  final String apiValue;
  final String label;
  final Color color;

  const AttendanceStatus(this.apiValue, this.label, this.color);

  /// Status yang bisa dipilih guru di presensi manual.
  static const choosable = [hadir, sakit, izin, alpa];

  static AttendanceStatus fromApi(String? value) =>
      values.firstWhere((s) => s.apiValue == value, orElse: () => belumAbsen);
}

/// Keterangan singkat satu catatan presensi. Jam masuk hanya bermakna untuk
/// Hadir; untuk status lain jam itu hanyalah waktu pencatatan.
String? attendanceNote(AttendanceStatus status, String? method, String? checkInTime) {
  if (method == 'auto_close') return 'Alpa otomatis (tidak diabsen)';
  if (status != AttendanceStatus.hadir) return null;
  final parts = [
    if (checkInTime != null) 'masuk ${checkInTime.length >= 5 ? checkInTime.substring(0, 5) : checkInTime}',
    if (method == 'face_scan') 'pindai wajah',
  ];
  return parts.isEmpty ? null : parts.join(' • ');
}

class StudentAttendance {
  final int studentId;
  final String nis;
  final String name;
  final AttendanceStatus status;
  final String? method; // face_scan, manual_teacher, auto_close

  String? get note => attendanceNote(status, method, checkInTime);
  final String? checkInTime;

  /// Wajah sudah didaftarkan admin; tanpa ini scan wajah pasti gagal.
  final bool faceEnrolled;

  const StudentAttendance({
    required this.studentId,
    required this.nis,
    required this.name,
    required this.status,
    this.method,
    this.checkInTime,
    this.faceEnrolled = false,
  });

  bool get byFaceScan => method == 'face_scan';

  factory StudentAttendance.fromJson(Map<String, dynamic> json) => StudentAttendance(
    studentId: (json['student_id'] as num).toInt(),
    nis: json['nis']?.toString() ?? '-',
    name: json['name']?.toString() ?? '-',
    status: AttendanceStatus.fromApi(json['status']?.toString()),
    method: json['method']?.toString(),
    checkInTime: json['check_in_time']?.toString(),
    faceEnrolled: json['face_enrolled'] == true,
  );
}

/// Respons GET /teacher/attendance/session.
class AttendanceSession {
  final int scheduleId;
  final String className;
  final String subject;
  final String timeRange; // "07.00 - 08.30"
  final List<StudentAttendance> students;

  /// Scan wajah hanya selama jam pelajaran; koreksi manual sampai akhir hari.
  /// Keduanya false untuk tanggal lampau (hanya dilihat).
  final bool scanOpen;
  final bool manualOpen;
  final String? confirmedAt; // "06:55:00": guru sudah konfirmasi mulai mengajar

  /// Pelajaran ditiadakan (libur/jam kosong); sesi hanya bisa dilihat.
  final LessonCancellation? cancellation;

  const AttendanceSession({
    required this.scheduleId,
    required this.className,
    required this.subject,
    required this.timeRange,
    required this.students,
    this.scanOpen = true,
    this.manualOpen = true,
    this.confirmedAt,
    this.cancellation,
  });

  int countOf(AttendanceStatus status) => students.where((s) => s.status == status).length;

  int get notEnrolledCount => students.where((s) => !s.faceEnrolled).length;

  /// Apakah sudah ada minimal satu siswa yang tercatat presensinya di server.
  bool get hasRecordedStudents =>
      students.any((s) => s.status != AttendanceStatus.belumAbsen);

  /// Mulai mengajar hanya bisa dibatalkan pada sesi aktif hari ini yang sudah
  /// dikonfirmasi guru dan belum ada siswa yang tercatat.
  bool get canCancelStart =>
      manualOpen &&
      cancellation == null &&
      confirmedAt != null &&
      !hasRecordedStudents;

  factory AttendanceSession.fromJson(Map<String, dynamic> json) {
    final schedule = json['schedule'] as Map<String, dynamic>;
    return AttendanceSession(
      scheduleId: (schedule['id'] as num).toInt(),
      className: schedule['class_name']?.toString() ?? '-',
      subject: schedule['subject']?.toString() ?? '-',
      timeRange: _timeRange(schedule['time']?.toString() ?? ''),
      // Respons lama belum punya field ini: anggap terbuka, server tetap yang memutuskan.
      scanOpen: schedule['scan_open'] as bool? ?? true,
      manualOpen: schedule['manual_open'] as bool? ?? true,
      confirmedAt: schedule['confirmed_at'] as String?,
      cancellation: LessonCancellation.fromJson(schedule['exception']),
      students: [
        for (final s in json['students'] as List<dynamic>)
          StudentAttendance.fromJson(s as Map<String, dynamic>),
      ],
    );
  }

  /// "07:00:00 - 08:30:00" -> "07.00 - 08.30".
  static String _timeRange(String raw) => raw
      .split(' - ')
      .map((t) => t.length >= 5 ? t.substring(0, 5).replaceAll(':', '.') : t)
      .join(' - ');
}
