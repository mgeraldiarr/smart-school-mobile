import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';

/// Tampilan per jenis notifikasi. Jenis dari server (`type`) dipetakan di
/// satu tempat ini; jenis baru yang belum dikenal tampil sebagai [info].
enum NotificationKind {
  attendance(Icons.check_rounded, AppColors.successText, AppColors.successTint),
  absent(Icons.person_off_outlined, AppColors.dangerText, AppColors.dangerTint),
  grade(Icons.bookmark_added_outlined, AppColors.brandBlue, AppColors.brandTint),
  schedule(Icons.calendar_today_outlined, AppColors.brandBlue, AppColors.brandTint),
  homeroom(Icons.groups_outlined, AppColors.violet, AppColors.violetTint),
  substitute(Icons.swap_horiz_rounded, AppColors.warningText, AppColors.warningTint),
  question(Icons.forum_outlined, AppColors.brandBlue, AppColors.brandTint),
  info(Icons.info_outline_rounded, AppColors.warningText, AppColors.warningTint);

  final IconData icon;
  final Color color;
  final Color background;

  const NotificationKind(this.icon, this.color, this.background);

  static NotificationKind fromType(String type) => switch (type) {
    'student_attendance' => attendance,
    'student_absent' => absent,
    'grade_posted' || 'grade_updated' => grade,
    'schedule_changed' || 'schedule_exception' => schedule,
    'homeroom_assigned' => homeroom,
    'substitute_assigned' || 'teacher_substituted' => substitute,
    'question_message' => question,
    _ => info,
  };
}

/// Satu item dari GET /notifications (kontrak API §5).
class AppNotification {
  final int id;
  final String type;
  final String title;
  final String body;
  final Map<String, dynamic> data;
  final DateTime createdAt;
  DateTime? readAt;

  AppNotification({
    required this.id,
    required this.type,
    required this.title,
    required this.body,
    required this.data,
    required this.createdAt,
    this.readAt,
  });

  NotificationKind get kind => NotificationKind.fromType(type);
  bool get isUnread => readAt == null;

  factory AppNotification.fromJson(Map<String, dynamic> json) => AppNotification(
    id: (json['id'] as num).toInt(),
    type: json['type']?.toString() ?? '',
    title: json['title']?.toString() ?? '',
    body: json['body']?.toString() ?? '',
    data: json['data'] is Map ? Map<String, dynamic>.from(json['data'] as Map) : const {},
    createdAt: DateTime.parse(json['created_at'] as String),
    readAt: json['read_at'] == null ? null : DateTime.parse(json['read_at'] as String),
  );
}

const _months = [
  'JANUARI', 'FEBRUARI', 'MARET', 'APRIL', 'MEI', 'JUNI',
  'JULI', 'AGUSTUS', 'SEPTEMBER', 'OKTOBER', 'NOVEMBER', 'DESEMBER',
];

/// Judul kelompok: "HARI INI", "KEMARIN", atau "20 NOVEMBER 2026".
/// Kedua tanggal harus dalam zona waktu yang sama (waktu lokal HP).
String notificationGroupLabel(DateTime created, DateTime now) {
  final day = DateTime(created.year, created.month, created.day);
  final today = DateTime(now.year, now.month, now.day);
  final diff = today.difference(day).inDays;
  if (diff == 0) return 'HARI INI';
  if (diff == 1) return 'KEMARIN';
  return '${created.day} ${_months[created.month - 1]} ${created.year}';
}
