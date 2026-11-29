import 'package:flutter_test/flutter_test.dart';
import 'package:smart_school_mobile/features/attendance/models/attendance_session.dart';
import 'package:smart_school_mobile/features/parent/models/child_data.dart';

void main() {
  test('kehadiran guru per pelajaran: pengganti ditampilkan ke wali', () {
    final today = ChildToday.fromJson({
      'student': {'name': 'Ahmad', 'nis': '1', 'class': '8-A'},
      'date_info': {'live_status': 'Belum Hadir'},
      'schedules_today': [
        {'subject': 'Matematika', 'teacher': 'Bu Dewi', 'time_slot': '07:00:00 - 08:00:00', 'status': 'Belum_Absen',
         'teacher_status': 'Digantikan', 'substitute_teacher': 'Pak Agus'},
        {'subject': 'IPA', 'teacher': 'Pak Agus', 'time_slot': '09:00:00 - 10:00:00', 'status': 'Belum_Absen'},
      ],
    });

    final math = today.lessons.first;
    expect(math.teacherStatus, TeacherPresence.substituted);
    expect(math.actualTeacher, 'Pak Agus');
    expect(math.teacherNote, 'Guru pengganti: Pak Agus');
    expect(today.lessons.last.teacherStatus, TeacherPresence.notConfirmed);
    expect(today.lessons.last.teacherNote, isNull);
  });

  test('status hari ini: jadwal, status, dan pelajaran berikutnya', () {
    final today = ChildToday.fromJson({
      'student': {'name': 'Ahmad', 'nis': '1', 'class': '8-A', 'homeroom_teacher': 'Bu Dewi'},
      'date_info': {'live_status': 'Hadir di Sekolah'},
      'schedules_today': [
        {'subject': 'Matematika', 'teacher': 'Bu Dewi', 'time_slot': '07:00:00 - 08:00:00',
         'status': 'Hadir', 'method': 'face_scan', 'check_in_time': '07:05'},
        {'subject': 'IPA', 'teacher': 'Pak Agus', 'time_slot': '09:00:00 - 10:00:00',
         'status': 'Belum_Absen', 'method': null, 'check_in_time': null},
      ],
    });

    expect(today.homeroomTeacher, 'Bu Dewi');
    expect(today.liveStatus, 'Hadir di Sekolah');
    expect(today.lessons.first.status, AttendanceStatus.hadir);
    expect(today.lessons.first.start, '07.00');
    expect(today.nextLesson(DateTime(2026, 11, 27, 8, 30))?.subject, 'IPA');
    expect(today.nextLesson(DateTime(2026, 11, 27, 10, 30)), isNull);
    expect(today.latestRecorded?.subject, 'Matematika');
  });

  test('nilai anak per mapel', () {
    final grades = ChildGrades.fromJson({
      'summary': {'total_assessments': 2, 'overall_average': 87.5},
      'grades_by_subject': [
        {
          'subject_name': 'Matematika',
          'average_score': 87.5,
          'assessments': [
            {'type': 'UTS', 'title': 'UTS Ganjil', 'score': 90, 'assessment_date': '2026-11-20', 'teacher_name': 'Bu Dewi'},
            {'type': 'Tugas', 'title': 'Tugas 1', 'score': 85, 'assessment_date': '2026-11-10', 'teacher_name': 'Bu Dewi'},
          ],
        },
      ],
    });

    expect(grades.overallAverage, 87.5);
    expect(grades.totalAssessments, 2);
    expect(grades.subjects.single.averageOf('UTS'), 90);
    expect(grades.subjects.single.averageOf('UAS'), isNull);
  });

  test('rekap presensi bulanan dan persentase hadir', () {
    final recap = AttendanceRecap.fromJson({
      'month': '2026-11',
      'summary': {'hadir': 8, 'sakit': 1, 'izin': 1, 'alpa': 0},
      'days': [
        {
          'date': '2026-11-23', 'day': 'Senin', 'hadir': 2, 'sakit': 0, 'izin': 0, 'alpa': 0,
          'records': [
            {'subject': 'Matematika', 'time_slot': '07:00 - 08:00', 'status': 'Hadir', 'check_in_time': '07:05'},
          ],
        },
      ],
    });

    expect(recap.total, 10);
    expect(recap.attendanceRate, 80);
    expect(recap.days.single.records.single.status, AttendanceStatus.hadir);
  });

  test('rekap kosong: persentase null', () {
    final recap = AttendanceRecap.fromJson({'month': '2026-11', 'summary': {}, 'days': []});
    expect(recap.attendanceRate, isNull);
  });

  test('jadwal mingguan anak', () {
    final week = ChildWeekSchedule.fromJson({
      'class': '8-A',
      'days': [
        {'day': 'Senin', 'schedules': [
          {'subject_name': 'Matematika', 'teacher_name': 'Bu Dewi', 'start_time': '07:00', 'end_time': '08:00'},
        ]},
        {'day': 'Selasa', 'schedules': []},
      ],
    });

    expect(week.className, '8-A');
    expect(week.lessonsOn('Senin').single.teacher, 'Bu Dewi');
    expect(week.lessonsOn('Rabu'), isEmpty);
  });
}
