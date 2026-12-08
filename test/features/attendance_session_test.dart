import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_school_mobile/core/network/api_service.dart';
import 'package:smart_school_mobile/features/attendance/models/attendance_session.dart';
import 'package:smart_school_mobile/features/attendance/providers/attendance_session_controller.dart';

Map<String, dynamic> sessionJson() => {
  'schedule': {'id': 12, 'class_name': '8-A', 'subject': 'Matematika', 'time': '07:00:00 - 08:30:00', 'date': '2026-11-28'},
  'summary': {'total_students': 2, 'hadir': 1, 'belum_absen': 1},
  'students': [
    {'student_id': 21, 'nis': '1', 'name': 'Ahmad', 'status': 'Hadir', 'method': 'face_scan', 'check_in_time': '07:05'},
    {'student_id': 22, 'nis': '2', 'name': 'Budi', 'status': 'Belum_Absen', 'method': null, 'check_in_time': null},
  ],
};

class FakeApi extends ApiService {
  FakeApi() : super.forTesting();

  final posts = <Map<String, dynamic>>[];
  final failFor = <int>{};

  @override
  Future<Response> get(String path, {Map<String, dynamic>? queryParameters}) async {
    expect(path, '/teacher/attendance/session');
    expect(queryParameters, {'schedule_id': 12});
    return Response(requestOptions: RequestOptions(path: path), statusCode: 200, data: {'data': sessionJson()});
  }

  @override
  Future<Response> post(String path, {dynamic data, Map<String, dynamic>? queryParameters}) async {
    final body = Map<String, dynamic>.from(data as Map);
    posts.add(body);
    if (failFor.contains(body['student_id'])) {
      throw DioException(
        requestOptions: RequestOptions(path: path),
        response: Response(
          requestOptions: RequestOptions(path: path),
          statusCode: 422,
          data: {'message': 'Jadwal ini berlangsung hari Senin, bukan hari ini.'},
        ),
      );
    }
    return Response(requestOptions: RequestOptions(path: path), statusCode: 200, data: {'status': 'success'});
  }
}

void main() {
  autoCloseTests();
  classSessionTests();
  test('status presensi memakai enum resmi backend', () {
    expect(AttendanceStatus.fromApi('Belum_Absen'), AttendanceStatus.belumAbsen);
    expect(AttendanceStatus.fromApi('Alpa'), AttendanceStatus.alpa);
    expect(AttendanceStatus.alpa.apiValue, 'Alpa');
    expect(AttendanceStatus.belumAbsen.label, 'Belum Absen');
  });

  test('sesi dibaca lengkap dari server', () {
    final s = AttendanceSession.fromJson(sessionJson());

    expect(s.className, '8-A');
    expect(s.subject, 'Matematika');
    expect(s.timeRange, '07.00 - 08.30');
    expect(s.students.first.status, AttendanceStatus.hadir);
    expect(s.students.first.byFaceScan, isTrue);
    expect(s.countOf(AttendanceStatus.belumAbsen), 1);
  });

  test('perubahan disimpan per siswa; yang gagal tetap tertunda dengan pesannya', () async {
    final api = FakeApi()..failFor.add(22);
    final c = AttendanceSessionController(scheduleId: 12, api: api);
    await c.load();

    c.setStatus(21, AttendanceStatus.sakit);
    c.setStatus(22, AttendanceStatus.izin);
    expect(c.pendingCount, 2);
    expect(c.statusOf(22), AttendanceStatus.izin);

    final saved = await c.savePending();

    expect(saved, 1);
    expect(api.posts.map((p) => p['status']), ['Sakit', 'Izin']);
    expect(c.pendingCount, 1); // Budi gagal, tetap tertunda
    expect(c.errorMessage, 'Jadwal ini berlangsung hari Senin, bukan hari ini.');
  });

  test('memilih status yang sama dengan server membatalkan perubahan', () async {
    final c = AttendanceSessionController(scheduleId: 12, api: FakeApi());
    await c.load();

    c.setStatus(21, AttendanceStatus.izin);
    c.setStatus(21, AttendanceStatus.hadir);

    expect(c.pendingCount, 0);
  });
}

void autoCloseTests() {
  test('jam masuk hanya untuk Hadir; Alpa otomatis diberi label', () {
    expect(attendanceNote(AttendanceStatus.hadir, 'face_scan', '07:05'), 'masuk 07:05 • pindai wajah');
    expect(attendanceNote(AttendanceStatus.hadir, 'manual_teacher', '07:20'), 'masuk 07:20');
    expect(attendanceNote(AttendanceStatus.alpa, 'auto_close', '08:00'), 'Alpa otomatis (tidak diabsen)');
    expect(attendanceNote(AttendanceStatus.sakit, 'manual_teacher', '09:10'), isNull);
    expect(attendanceNote(AttendanceStatus.belumAbsen, null, null), isNull);
  });
}

void classSessionTests() {
  test('sesi membawa aturan scan/manual, status guru, dan tanda wajah', () {
    final base = sessionJson();
    final students = [for (final s in base['students'] as List) Map<String, dynamic>.from(s as Map)];
    students.first['face_enrolled'] = true;
    final json = {
      ...base,
      'schedule': <String, dynamic>{
        ...base['schedule'] as Map<String, dynamic>,
        'scan_open': false,
        'manual_open': true,
        'teacher_attendance_status': 'Hadir',
        'confirmed_at': '06:55:00',
      },
      'students': students,
    };

    final s = AttendanceSession.fromJson(json);

    expect(s.scanOpen, isFalse);
    expect(s.manualOpen, isTrue);
    expect(s.confirmedAt, '06:55:00');
    expect(s.students.first.faceEnrolled, isTrue);
    expect(s.students.last.faceEnrolled, isFalse);
    expect(s.notEnrolledCount, 1);
  });

  test('respons lama tanpa field baru: scan & manual dianggap terbuka', () {
    final s = AttendanceSession.fromJson(sessionJson());

    expect(s.scanOpen, isTrue);
    expect(s.manualOpen, isTrue);
  });

  test('canCancelStart hanya true bila sudah dikonfirmasi, sesi aktif, dan belum ada siswa tercatat', () {
    Map<String, dynamic> buildSession({
      String? confirmedAt = '06:55:00',
      bool manualOpen = true,
      Map<String, dynamic>? exception,
      String firstStudentStatus = 'Belum_Absen',
    }) => {
      'schedule': {
        'id': 12,
        'class_name': '8-A',
        'subject': 'Matematika',
        'time': '07:00:00 - 08:30:00',
        'date': '2026-11-28',
        'scan_open': true,
        'manual_open': manualOpen,
        'confirmed_at': confirmedAt,
        'exception': exception,
      },
      'students': [
        {'student_id': 21, 'nis': '1', 'name': 'Ahmad', 'status': firstStudentStatus},
        {'student_id': 22, 'nis': '2', 'name': 'Budi', 'status': 'Belum_Absen'},
      ],
    };

    expect(AttendanceSession.fromJson(buildSession()).canCancelStart, isTrue);
    expect(AttendanceSession.fromJson(buildSession(confirmedAt: null)).canCancelStart, isFalse);
    expect(AttendanceSession.fromJson(buildSession(firstStudentStatus: 'Hadir')).canCancelStart, isFalse);
    expect(AttendanceSession.fromJson(buildSession(firstStudentStatus: 'Izin')).canCancelStart, isFalse);
    expect(AttendanceSession.fromJson(buildSession(manualOpen: false)).canCancelStart, isFalse);
    expect(
      AttendanceSession.fromJson(
        buildSession(exception: {'type': 'jam_kosong', 'note': 'Rapat'}),
      ).canCancelStart,
      isFalse,
    );
  });
}
