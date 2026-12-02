import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_school_mobile/core/network/api_service.dart';
import 'package:smart_school_mobile/features/attendance/models/attendance_meeting.dart';
import 'package:smart_school_mobile/features/attendance/providers/attendance_history_controller.dart';
import 'package:smart_school_mobile/features/attendance/providers/attendance_session_controller.dart';

Map<String, dynamic> meetingJson(String date, {bool canOpen = true, bool substitute = false}) => {
  'schedule_id': 12,
  'date': date,
  'day': 'Senin',
  'subject_name': 'Matematika',
  'class_name': '8-A',
  'class_id': 3,
  'subject_id': 2,
  'start_time': '07:00',
  'end_time': '08:00',
  'is_substitute': substitute,
  'original_teacher_name': substitute ? 'Budi' : null,
  'substitute_teacher_name': canOpen ? null : 'Siti',
  'teacher_attendance_status': canOpen ? 'Hadir' : 'Digantikan',
  'can_open': canOpen,
  'summary': {'total_students': 30, 'hadir': 24, 'sakit': 1, 'izin': 0, 'alpa': 5, 'belum_absen': 0},
};

class FakeApi extends ApiService {
  FakeApi() : super.forTesting();

  final gets = <(String, Map<String, dynamic>?)>[];

  @override
  Future<Response> get(String path, {Map<String, dynamic>? queryParameters}) async {
    gets.add((path, queryParameters));
    if (path == '/teacher/attendance/session') {
      return _ok({
        'schedule': {'id': 12, 'class_name': '8-A', 'subject': 'Matematika', 'time': '07:00:00 - 08:00:00',
          'date': queryParameters?['date'], 'scan_open': false, 'manual_open': false},
        'students': <dynamic>[],
      });
    }
    final page = queryParameters?['page'] as int? ?? 1;
    return _ok({
      'items': page == 1
          ? [meetingJson('2026-11-30'), meetingJson('2026-11-23', canOpen: false)]
          : [meetingJson('2026-11-16')],
      'meta': {'current_page': page, 'last_page': 2, 'total': 3},
    });
  }

  Response _ok(Map<String, dynamic> data) =>
      Response(requestOptions: RequestOptions(), statusCode: 200, data: {'status': 'success', 'data': data});
}

void main() {
  test('pertemuan dibaca dari server, termasuk ringkasan dan status pengganti', () {
    final m = AttendanceMeeting.fromJson(meetingJson('2026-11-23', canOpen: false));

    expect(m.date, DateTime(2026, 11, 23));
    expect(m.canOpen, isFalse);
    expect(m.substituteTeacherName, 'Siti');
    expect(m.summary.hadir, 24);
    expect(m.summaryText, '24 hadir • 1 sakit • 5 alpa');
  });

  test('pertemuan jadi jadwal untuk membuka Sesi Kelas', () {
    final s = AttendanceMeeting.fromJson(meetingJson('2026-11-30', substitute: true)).toSchedule();

    expect(s.id, 12);
    expect(s.classId, 3);
    expect(s.timeRange, '07.00 - 08.00');
    expect(s.isSubstitute, isTrue);
  });

  test('riwayat memuat halaman berikutnya dan bisa disaring per jadwal', () async {
    final api = FakeApi();
    final c = AttendanceHistoryController(api: api);

    await c.refresh();
    await c.loadMore();
    await c.loadMore();
    expect(c.items.map((m) => m.isoDate), ['2026-11-30', '2026-11-23', '2026-11-16']);
    expect(c.hasMore, isFalse);

    await c.setFilter(12);
    expect(api.gets.last.$2, {'page': 1, 'schedule_id': 12});
    expect(c.items.length, 2);
  });

  test('sesi tanggal lampau diminta dengan parameter date', () async {
    final api = FakeApi();
    final c = AttendanceSessionController(scheduleId: 12, date: '2026-11-23', api: api);

    await c.load();

    expect(api.gets.single.$2, {'schedule_id': 12, 'date': '2026-11-23'});
    expect(c.session?.manualOpen, isFalse);
  });
}
