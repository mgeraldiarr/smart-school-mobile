import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_school_mobile/core/network/api_service.dart';
import 'package:smart_school_mobile/features/attendance/models/attendance_session.dart';
import 'package:smart_school_mobile/features/notifications/models/app_notification.dart';
import 'package:smart_school_mobile/features/parent/models/child_data.dart';
import 'package:smart_school_mobile/features/teacher/models/teacher_schedule.dart';
import 'package:smart_school_mobile/features/teacher/providers/teacher_provider.dart';

Map<String, dynamic> lesson(int id, String start, String end, {Map<String, dynamic>? exception}) => {
  'id': id,
  'class_id': 3,
  'class_name': '8-A',
  'subject_id': 2,
  'subject_name': 'Matematika',
  'day_of_week': 'Senin',
  'start_time': start,
  'end_time': end,
  'teacher_attendance_status': 'Belum_Konfirmasi',
  'confirmed_at': null,
  'exception': exception,
};

class FakeApi extends ApiService {
  FakeApi(this.items) : super.forTesting();

  final List<Map<String, dynamic>> items;

  @override
  Future<Response> get(String path, {Map<String, dynamic>? queryParameters}) async =>
      Response(requestOptions: RequestOptions(path: path), statusCode: 200, data: {'data': items});
}

void main() {
  const jamKosong = {'type': 'jam_kosong', 'note': 'Rapat guru'};

  test('jadwal dengan exception dianggap ditiadakan dan tidak bisa dilapor berhalangan', () {
    final schedule = TeacherSchedule.fromJson(lesson(1, '07:00', '08:00', exception: jamKosong));

    expect(schedule.isCancelled, isTrue);
    expect(schedule.cancellation!.label, 'Jam kosong: Rapat guru');
    expect(schedule.canReportUnavailable(DateTime(2026, 11, 23, 6)), isFalse);

    final normal = TeacherSchedule.fromJson(lesson(2, '09:00', '10:00'));
    expect(normal.isCancelled, isFalse);
    expect(normal.canReportUnavailable(DateTime(2026, 11, 23, 6)), isTrue);
  });

  test('label libur', () {
    expect(LessonCancellation.fromJson({'type': 'libur', 'note': 'Libur semester'})!.label, 'Libur: Libur semester');
    expect(LessonCancellation.fromJson(null), isNull);
  });

  test('dashboard guru: pelajaran ditiadakan tidak dihitung jadwal aktif maupun jam mengajar', () async {
    final provider = TeacherProvider(api: FakeApi([
      lesson(1, '07:00', '08:00', exception: jamKosong),
      lesson(2, '09:00', '10:00'),
    ]));
    await provider.loadTodaySchedules(now: DateTime(2026, 11, 23, 6));

    final remaining = provider.remainingSchedules(DateTime(2026, 11, 23, 6));
    expect(remaining.map((s) => s.id), [2]);
    expect(provider.cancelledSchedules.map((s) => s.id), [1]);
    expect(provider.teachingHours, 1);
  });

  test('sesi kelas membaca exception', () {
    final session = AttendanceSession.fromJson({
      'schedule': {
        'id': 1,
        'class_name': '8-A',
        'subject': 'Matematika',
        'time': '07:00:00 - 08:00:00',
        'scan_open': false,
        'manual_open': false,
        'exception': {'type': 'libur', 'note': 'Libur semester'},
      },
      'students': <dynamic>[],
    });

    expect(session.cancellation!.isHoliday, isTrue);
    expect(session.manualOpen, isFalse);
  });

  test('wali: pelajaran berikutnya melewati yang ditiadakan', () {
    final today = ChildToday.fromJson({
      'student': {'name': 'Ahmad', 'nis': '1', 'class': '8-A'},
      'date_info': {'live_status': 'Pelajaran belum dimulai'},
      'schedules_today': [
        {'subject': 'Matematika', 'teacher': 'Bu Siti', 'time_slot': '07:00:00 - 08:00:00', 'status': 'Belum_Absen', 'exception': jamKosong},
        {'subject': 'IPA', 'teacher': 'Pak Budi', 'time_slot': '09:00:00 - 10:00:00', 'status': 'Belum_Absen', 'exception': null},
      ],
    });

    expect(today.lessons.first.teacherNote, 'Jam kosong: Rapat guru');
    expect(today.nextLesson(DateTime(2026, 11, 23, 6))!.subject, 'IPA');
  });

  test('notifikasi schedule_exception tampil sebagai jadwal', () {
    expect(NotificationKind.fromType('schedule_exception'), NotificationKind.schedule);
  });
}
