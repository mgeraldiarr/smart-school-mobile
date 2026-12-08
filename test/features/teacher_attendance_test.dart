import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_school_mobile/core/network/api_service.dart';
import 'package:smart_school_mobile/features/teacher/models/teacher_schedule.dart';
import 'package:smart_school_mobile/features/teacher/providers/teacher_provider.dart';

Map<String, dynamic> scheduleJson({
  bool isSubstitute = false,
  String status = 'Belum_Konfirmasi',
  String? confirmedAt,
  String? original,
  String? substitute,
}) => {
  'id': 12,
  'class_id': 3,
  'class_name': '8-A',
  'subject_id': 2,
  'subject_name': 'Matematika',
  'day_of_week': 'Senin',
  'start_time': '07:00',
  'end_time': '08:00',
  'is_substitute': isSubstitute,
  'original_teacher_name': original,
  'substitute_teacher_name': substitute,
  'teacher_attendance_status': status,
  'confirmed_at': confirmedAt,
  'exception': null,
};

DioException error(int code, String message) {
  final options = RequestOptions(path: '/x');
  return DioException(
    requestOptions: options,
    response: Response(requestOptions: options, statusCode: code, data: {'status': 'error', 'message': message}),
  );
}

class FakeApi extends ApiService {
  FakeApi() : super.forTesting();

  final gets = <Map<String, dynamic>?>[];
  final posts = <(String, Map<String, dynamic>)>[];
  DioException? postError;

  @override
  Future<Response> get(String path, {Map<String, dynamic>? queryParameters}) async {
    gets.add(queryParameters);
    return Response(requestOptions: RequestOptions(path: path), statusCode: 200, data: {
      'data': [scheduleJson()],
    });
  }

  @override
  Future<Response> post(String path, {dynamic data, Map<String, dynamic>? queryParameters}) async {
    posts.add((path, Map<String, dynamic>.from(data as Map)));
    if (postError != null) throw postError!;
    return Response(requestOptions: RequestOptions(path: path), statusCode: 201, data: {
      'status': 'success',
      'message': 'Kehadiran Anda tercatat.',
      'data': {'status': 'Hadir', 'confirmed_at': '06:50:00'},
    });
  }
}

void main() {
  summaryTests();
  group('TeacherSchedule (kehadiran guru)', () {
    test('status kehadiran guru dan pengganti dibaca dari server', () {
      final s = TeacherSchedule.fromJson(scheduleJson(
        isSubstitute: true,
        status: 'Digantikan',
        original: 'Budi, S.Pd.',
        confirmedAt: '07:01:00',
      ));

      expect(s.isSubstitute, isTrue);
      expect(s.originalTeacherName, 'Budi, S.Pd.');
      expect(s.presence, TeacherPresence.substituted);
      expect(s.isStarted, isTrue);
      expect(s.handedOver, isFalse); // Pengganti yang menjalankan pelajaran.
    });

    test('jadwal tanpa field baru (filter hari) tetap terbaca', () {
      final s = TeacherSchedule.fromJson({...scheduleJson()}
        ..remove('teacher_attendance_status')
        ..remove('is_substitute'));

      expect(s.presence, TeacherPresence.notConfirmed);
      expect(s.isSubstitute, isFalse);
    });

    test('guru pemilik yang sudah digantikan tidak bisa menjalankan pelajaran', () {
      final s = TeacherSchedule.fromJson(scheduleJson(status: 'Digantikan', substitute: 'Siti'));

      expect(s.handedOver, isTrue);
      expect(s.substituteTeacherName, 'Siti');
      expect(s.canReportUnavailable(DateTime(2026, 11, 23, 6)), isFalse);
    });

    test('konfirmasi dibuka 15 menit sebelum mulai sampai jam selesai', () {
      final s = TeacherSchedule.fromJson(scheduleJson());

      expect(s.isStartWindowOpen(DateTime(2026, 11, 23, 6, 44)), isFalse);
      expect(s.isStartWindowOpen(DateTime(2026, 11, 23, 6, 45)), isTrue);
      expect(s.isStartWindowOpen(DateTime(2026, 11, 23, 8, 0)), isTrue);
      expect(s.isStartWindowOpen(DateTime(2026, 11, 23, 8, 1)), isFalse);
    });

    test('lapor berhalangan hanya sebelum dimulai dan sebelum jam selesai', () {
      expect(TeacherSchedule.fromJson(scheduleJson()).canReportUnavailable(DateTime(2026, 11, 23, 7, 30)), isTrue);
      expect(TeacherSchedule.fromJson(scheduleJson()).canReportUnavailable(DateTime(2026, 11, 23, 8, 1)), isFalse);
      expect(
        TeacherSchedule.fromJson(scheduleJson(status: 'Hadir', confirmedAt: '06:50:00'))
            .canReportUnavailable(DateTime(2026, 11, 23, 7)),
        isFalse,
      );
      expect(
        TeacherSchedule.fromJson(scheduleJson(isSubstitute: true, status: 'Digantikan'))
            .canReportUnavailable(DateTime(2026, 11, 23, 6)),
        isFalse,
      );
    });
  });

  group('TeacherProvider', () {
    test('jadwal hari ini diminta per tanggal', () async {
      final api = FakeApi();
      await TeacherProvider(api: api).loadTodaySchedules(now: DateTime(2026, 11, 23, 6));

      expect(api.gets.single, {'date': '2026-11-23'});
    });

    test('mulai mengajar berhasil, lalu jadwal dimuat ulang', () async {
      final api = FakeApi();
      final p = TeacherProvider(api: api);
      final s = TeacherSchedule.fromJson(scheduleJson());

      final result = await p.startTeaching(s);

      expect(api.posts.single.$1, '/teacher/attendance/start');
      expect(api.posts.single.$2, {'schedule_id': 12});
      expect(result.ok, isTrue);
      expect(result.message, 'Kehadiran Anda tercatat.');
      expect(api.gets, isNotEmpty);
    });

    test('sudah dikonfirmasi (409) tetap boleh lanjut ke presensi', () async {
      final api = FakeApi()..postError = error(409, 'Pelajaran ini sudah dikonfirmasi pada pukul 06:50 WIB.');
      final result = await TeacherProvider(api: api).startTeaching(TeacherSchedule.fromJson(scheduleJson()));

      expect(result.ok, isTrue);
      expect(result.message, contains('sudah dikonfirmasi'));
    });

    test('di luar waktu konfirmasi (422) ditolak dengan pesan server', () async {
      final api = FakeApi()..postError = error(422, 'Konfirmasi mengajar hanya bisa 15 menit sebelum...');
      final result = await TeacherProvider(api: api).startTeaching(TeacherSchedule.fromJson(scheduleJson()));

      expect(result.ok, isFalse);
      expect(result.message, startsWith('Konfirmasi mengajar hanya bisa'));
    });

    test('lapor berhalangan mengirim alasan, keterangan, dan tanggal hari ini', () async {
      final api = FakeApi();
      final result = await TeacherProvider(api: api).reportUnavailable(
        TeacherSchedule.fromJson(scheduleJson()),
        reason: 'Sakit',
        note: 'Demam',
        now: DateTime(2026, 11, 23, 6),
      );

      expect(result.ok, isTrue);
      expect(api.posts.single.$1, '/teacher/attendance/unavailable');
      expect(api.posts.single.$2, {'schedule_id': 12, 'date': '2026-11-23', 'reason': 'Sakit', 'note': 'Demam'});
    });

    test('batalkan mulai mengajar memanggil cancel-start lalu memuat ulang jadwal', () async {
      final api = FakeApi();
      final result = await TeacherProvider(api: api).cancelStartTeaching(
        12,
        now: DateTime(2026, 11, 23, 7, 5),
      );

      expect(result.ok, isTrue);
      expect(api.posts.single.$1, '/teacher/attendance/cancel-start');
      expect(api.posts.single.$2, {'schedule_id': 12});
      expect(api.gets.single, {'date': '2026-11-23'});
    });

    test('batalkan mulai mengajar yang ditolak server (422) meneruskan pesan error', () async {
      final api = FakeApi()
        ..postError = error(422, 'Mulai mengajar tidak bisa dibatalkan karena sudah ada siswa yang tercatat.');
      final result = await TeacherProvider(api: api).cancelStartTeaching(12);

      expect(result.ok, isFalse);
      expect(result.message, contains('sudah ada siswa yang tercatat'));
    });
  });
}

void summaryTests() {
  test('ringkasan hadir per jadwal untuk kartu dashboard', () {
    final s = TeacherSchedule.fromJson({
      ...scheduleJson(),
      'attendance_summary': {'total_students': 30, 'hadir': 24, 'sakit': 1, 'izin': 0, 'alpa': 5, 'belum_absen': 0},
    });

    expect(s.summary?.hadir, 24);
    expect(s.summary?.total, 30);
    expect(s.summary?.recorded, 30);
    expect(TeacherSchedule.fromJson(scheduleJson()).summary, isNull);
  });

  test('jam konfirmasi dibuka: 15 menit sebelum mulai', () {
    expect(TeacherSchedule.fromJson(scheduleJson()).startWindowOpensAt, '06.45');
  });
}
