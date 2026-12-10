import '../../attendance/models/attendance_session.dart';
import '../../teacher/models/teacher_schedule.dart' show LessonCancellation, TeacherPresence;
export '../../teacher/models/teacher_schedule.dart' show LessonCancellation, TeacherPresence;

/// Data anak untuk wali murid, semuanya dari server:
/// - [ChildToday]        GET /parent/student-status
/// - [ChildGrades]       GET /parent/student-grades
/// - [AttendanceRecap]   GET /parent/attendance-recap
/// - [ChildWeekSchedule] GET /parent/schedules

String _str(dynamic v, [String fallback = '-']) {
  final s = v?.toString().trim();
  return (s == null || s.isEmpty) ? fallback : s;
}

int _int(dynamic v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}') ?? 0;

double? _double(dynamic v) => v is num ? v.toDouble() : double.tryParse('${v ?? ''}');

/// "07:00:00" atau "07:00" -> "07.00".
String _clock(String raw) => raw.length >= 5 ? raw.substring(0, 5).replaceAll(':', '.') : raw;

int _minutes(String clock) {
  final parts = clock.split(RegExp('[.:]'));
  if (parts.length < 2) return 0;
  return (int.tryParse(parts[0]) ?? 0) * 60 + (int.tryParse(parts[1]) ?? 0);
}

List<Map<String, dynamic>> _maps(dynamic v) =>
    v is List ? v.whereType<Map<String, dynamic>>().toList() : const [];

// ---------------------------------------------------------------------------

class ChildLesson {
  final String subject;
  final String teacher;
  final String start; // "07.00"
  final String end;
  final AttendanceStatus status;
  final String? checkInTime;
  final String? method;

  /// Kehadiran guru hari ini (hanya dari GET /parent/student-status).
  final TeacherPresence teacherStatus;
  final String? substituteTeacher;

  /// Pelajaran ditiadakan hari itu (libur/jam kosong).
  final LessonCancellation? cancellation;

  const ChildLesson({
    required this.subject,
    required this.teacher,
    required this.start,
    required this.end,
    this.status = AttendanceStatus.belumAbsen,
    this.checkInTime,
    this.method,
    this.teacherStatus = TeacherPresence.notConfirmed,
    this.substituteTeacher,
    this.cancellation,
  });

  String get timeRange => '$start - $end';

  /// "masuk 07:05 • pindai wajah", "Alpa otomatis (tidak diabsen)", atau null.
  String? get attendanceInfo => attendanceNote(status, method, checkInTime);

  /// Guru yang benar-benar mengajar hari ini.
  String get actualTeacher => substituteTeacher ?? teacher;

  bool get isCancelled => cancellation != null;

  /// Keterangan singkat untuk wali, atau null bila belum ada kabar.
  String? get teacherNote => cancellation?.label ?? switch (teacherStatus) {
    TeacherPresence.substituted => 'Guru pengganti: ${substituteTeacher ?? '-'}',
    TeacherPresence.unavailable => 'Guru berhalangan',
    TeacherPresence.present => 'Guru hadir',
    TeacherPresence.notConfirmed => null,
  };
}

class ChildToday {
  final String name;
  final String nis;
  final String className;
  final String? homeroomTeacher;
  final String liveStatus;
  final List<ChildLesson> lessons;

  const ChildToday({
    required this.name,
    required this.nis,
    required this.className,
    required this.liveStatus,
    required this.lessons,
    this.homeroomTeacher,
  });

  factory ChildToday.fromJson(Map<String, dynamic> json) {
    final student = json['student'] as Map<String, dynamic>? ?? const {};
    final info = json['date_info'] as Map<String, dynamic>? ?? const {};
    return ChildToday(
      name: _str(student['name']),
      nis: _str(student['nis']),
      className: _str(student['class']),
      homeroomTeacher: student['homeroom_teacher']?.toString(),
      liveStatus: _str(info['live_status'], 'Belum Hadir'),
      lessons: [
        for (final s in _maps(json['schedules_today']))
          () {
            final slot = _str(s['time_slot'], ' - ').split(' - ');
            return ChildLesson(
              subject: _str(s['subject']),
              teacher: _str(s['teacher']),
              start: _clock(slot.first),
              end: _clock(slot.length > 1 ? slot[1] : ''),
              status: AttendanceStatus.fromApi(s['status']?.toString()),
              checkInTime: s['check_in_time']?.toString(),
              method: s['method']?.toString(),
              teacherStatus: TeacherPresence.fromApi(s['teacher_status']?.toString()),
              substituteTeacher: s['substitute_teacher']?.toString(),
              cancellation: LessonCancellation.fromJson(s['exception']),
            );
          }(),
      ],
    );
  }

  /// Pelajaran yang belum dimulai pada jam [now] dan tidak ditiadakan; null bila sudah habis.
  ChildLesson? nextLesson(DateTime now) {
    final current = now.hour * 60 + now.minute;
    for (final l in lessons) {
      if (!l.isCancelled && _minutes(l.start) > current) return l;
    }
    return null;
  }

  /// Presensi terakhir yang sudah tercatat hari ini.
  ChildLesson? get latestRecorded {
    final recorded = lessons.where((l) => l.status != AttendanceStatus.belumAbsen);
    return recorded.isEmpty ? null : recorded.last;
  }
}

// ---------------------------------------------------------------------------

class ChildAssessment {
  final String type; // Tugas, UTS, UAS
  final String title;
  final double score;
  final DateTime? date;
  final String teacher;
  final String? notes;

  const ChildAssessment({
    required this.type,
    required this.title,
    required this.score,
    required this.teacher,
    this.date,
    this.notes,
  });
}

class ChildSubjectGrades {
  final String subject;
  final double average;
  final List<ChildAssessment> assessments;

  const ChildSubjectGrades({required this.subject, required this.average, required this.assessments});

  double? averageOf(String type) {
    final scores = [for (final a in assessments) if (a.type == type) a.score];
    return scores.isEmpty ? null : scores.reduce((a, b) => a + b) / scores.length;
  }
}

class ChildGrades {
  final double? overallAverage;
  final int totalAssessments;
  final List<ChildSubjectGrades> subjects;

  const ChildGrades({required this.overallAverage, required this.totalAssessments, required this.subjects});

  factory ChildGrades.fromJson(Map<String, dynamic> json) {
    final summary = json['summary'] as Map<String, dynamic>? ?? const {};
    final total = _int(summary['total_assessments']);
    return ChildGrades(
      overallAverage: total == 0 ? null : _double(summary['overall_average']),
      totalAssessments: total,
      subjects: [
        for (final s in _maps(json['grades_by_subject']))
          ChildSubjectGrades(
            subject: _str(s['subject_name']),
            average: _double(s['average_score']) ?? 0,
            assessments: [
              for (final a in _maps(s['assessments']))
                ChildAssessment(
                  type: _str(a['type']),
                  title: _str(a['title']),
                  score: _double(a['score']) ?? 0,
                  date: DateTime.tryParse('${a['assessment_date']}'),
                  teacher: _str(a['teacher_name']),
                  notes: a['teacher_notes']?.toString(),
                ),
            ],
          ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------

class RecapDay {
  final DateTime date;
  final String day;
  final int hadir, sakit, izin, alpa;
  final List<ChildLesson> records;

  const RecapDay({
    required this.date,
    required this.day,
    required this.hadir,
    required this.sakit,
    required this.izin,
    required this.alpa,
    required this.records,
  });
}

class AttendanceRecap {
  final String month; // YYYY-MM
  final int hadir, sakit, izin, alpa;
  final List<RecapDay> days;

  const AttendanceRecap({
    required this.month,
    required this.hadir,
    required this.sakit,
    required this.izin,
    required this.alpa,
    required this.days,
  });

  int get total => hadir + sakit + izin + alpa;

  /// Persentase hadir (0-100), null bila belum ada catatan.
  int? get attendanceRate => total == 0 ? null : (hadir * 100 / total).round();

  factory AttendanceRecap.fromJson(Map<String, dynamic> json) {
    final summary = json['summary'] is Map ? json['summary'] as Map : const {};
    return AttendanceRecap(
      month: _str(json['month']),
      hadir: _int(summary['hadir']),
      sakit: _int(summary['sakit']),
      izin: _int(summary['izin']),
      alpa: _int(summary['alpa']),
      days: [
        for (final d in _maps(json['days']))
          RecapDay(
            date: DateTime.tryParse('${d['date']}') ?? DateTime.now(),
            day: _str(d['day']),
            hadir: _int(d['hadir']),
            sakit: _int(d['sakit']),
            izin: _int(d['izin']),
            alpa: _int(d['alpa']),
            records: [
              for (final r in _maps(d['records']))
                () {
                  final slot = _str(r['time_slot'], ' - ').split(' - ');
                  return ChildLesson(
                    subject: _str(r['subject']),
                    teacher: '-',
                    start: _clock(slot.first),
                    end: _clock(slot.length > 1 ? slot[1] : ''),
                    status: AttendanceStatus.fromApi(r['status']?.toString()),
                    checkInTime: r['check_in_time']?.toString(),
                    method: r['method']?.toString(),
                  );
                }(),
            ],
          ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------

class ChildWeekSchedule {
  final String className;

  /// Nama hari -> pelajaran, urut per jam (dari server).
  final Map<String, List<ChildLesson>> days;

  const ChildWeekSchedule({required this.className, required this.days});

  List<ChildLesson> lessonsOn(String day) => days[day] ?? const [];

  factory ChildWeekSchedule.fromJson(Map<String, dynamic> json) => ChildWeekSchedule(
    className: _str(json['class']),
    days: {
      for (final d in _maps(json['days']))
        _str(d['day']): [
          for (final s in _maps(d['schedules']))
            ChildLesson(
              subject: _str(s['subject_name']),
              teacher: _str(s['teacher_name']),
              start: _clock(_str(s['start_time'], '')),
              end: _clock(_str(s['end_time'], '')),
              cancellation: LessonCancellation.fromJson(s['exception']),
            ),
        ],
    },
  );
}
