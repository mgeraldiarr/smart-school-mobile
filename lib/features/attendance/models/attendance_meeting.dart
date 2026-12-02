import '../../teacher/models/teacher_schedule.dart';

/// Satu pertemuan yang sudah berjalan (GET /teacher/attendance/history).
class AttendanceMeeting {
  final int scheduleId;
  final DateTime date;
  final String isoDate; // "2026-11-23", dikirim lagi ke GET session?date=
  final String day;
  final String subjectName;
  final String className;
  final int classId;
  final int subjectId;
  final String startTime;
  final String endTime;
  final bool isSubstitute;
  final String? originalTeacherName;
  final String? substituteTeacherName;
  final TeacherPresence presence;

  /// false bila pertemuan ini diajar guru pengganti (guru pemilik tidak bisa membukanya).
  final bool canOpen;
  final AttendanceSummary summary;

  const AttendanceMeeting({
    required this.scheduleId,
    required this.date,
    required this.isoDate,
    required this.day,
    required this.subjectName,
    required this.className,
    required this.classId,
    required this.subjectId,
    required this.startTime,
    required this.endTime,
    required this.isSubstitute,
    required this.presence,
    required this.canOpen,
    required this.summary,
    this.originalTeacherName,
    this.substituteTeacherName,
  });

  factory AttendanceMeeting.fromJson(Map<String, dynamic> json) {
    final iso = json['date'] as String;
    return AttendanceMeeting(
      scheduleId: (json['schedule_id'] as num).toInt(),
      date: DateTime.parse(iso),
      isoDate: iso,
      day: json['day'] as String? ?? '',
      subjectName: json['subject_name'] as String? ?? '-',
      className: json['class_name'] as String? ?? '-',
      classId: (json['class_id'] as num?)?.toInt() ?? 0,
      subjectId: (json['subject_id'] as num?)?.toInt() ?? 0,
      startTime: json['start_time'] as String? ?? '00:00',
      endTime: json['end_time'] as String? ?? '00:00',
      isSubstitute: json['is_substitute'] == true,
      originalTeacherName: json['original_teacher_name'] as String?,
      substituteTeacherName: json['substitute_teacher_name'] as String?,
      presence: TeacherPresence.fromApi(json['teacher_attendance_status'] as String?),
      canOpen: json['can_open'] != false,
      summary: AttendanceSummary.fromJson(json['summary'] as Map<String, dynamic>? ?? const {}),
    );
  }

  /// "24 hadir • 1 sakit • 5 alpa" (status bernilai 0 tidak ditulis).
  String get summaryText {
    final parts = [
      '${summary.hadir} hadir',
      if (summary.sakit > 0) '${summary.sakit} sakit',
      if (summary.izin > 0) '${summary.izin} izin',
      if (summary.alpa > 0) '${summary.alpa} alpa',
      if (summary.belumAbsen > 0) '${summary.belumAbsen} belum absen',
    ];
    return parts.join(' • ');
  }

  TeacherSchedule toSchedule() => TeacherSchedule(
    id: scheduleId,
    classId: classId,
    className: className,
    subjectId: subjectId,
    subjectName: subjectName,
    dayOfWeek: day,
    startTime: startTime,
    endTime: endTime,
    isSubstitute: isSubstitute,
    originalTeacherName: originalTeacherName,
    substituteTeacherName: substituteTeacherName,
    presence: presence,
    summary: summary,
  );
}
