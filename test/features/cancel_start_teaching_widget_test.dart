import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:smart_school_mobile/core/network/api_service.dart';
import 'package:smart_school_mobile/features/attendance/screens/class_session_screen.dart';
import 'package:smart_school_mobile/features/attendance/screens/teaching_confirmation_screen.dart';
import 'package:smart_school_mobile/features/teacher/models/teacher_schedule.dart';
import 'package:smart_school_mobile/features/teacher/providers/teacher_provider.dart';

class _FakeSessionApi extends ApiService {
  _FakeSessionApi({
    this.confirmedAt = '06:55:00',
    this.recordedStatuses = const ['Belum_Absen', 'Belum_Absen'],
  }) : super.forTesting();

  String? confirmedAt;
  List<String> recordedStatuses;
  final posts = <(String, Map<String, dynamic>)>[];

  Map<String, dynamic> _schedulePayload() => {
    'id': 12,
    'class_id': 3,
    'class_name': '8-A',
    'subject_id': 2,
    'subject_name': 'Matematika',
    'day_of_week': 'Senin',
    'start_time': '07:00',
    'end_time': '08:00',
    'is_substitute': false,
    'teacher_attendance_status': confirmedAt == null ? 'Belum_Konfirmasi' : 'Hadir',
    'confirmed_at': confirmedAt,
    'exception': null,
  };

  Map<String, dynamic> _sessionPayload() => {
    'schedule': {
      'id': 12,
      'class_name': '8-A',
      'subject': 'Matematika',
      'time': '07:00:00 - 08:00:00',
      'date': '2026-11-23',
      'scan_open': true,
      'manual_open': true,
      'teacher_attendance_status': confirmedAt == null ? 'Belum_Konfirmasi' : 'Hadir',
      'confirmed_at': confirmedAt,
      'exception': null,
    },
    'students': [
      for (var i = 0; i < recordedStatuses.length; i++)
        {
          'student_id': 20 + i,
          'nis': '2026000$i',
          'name': 'Siswa ${i + 1}',
          'status': recordedStatuses[i],
          'face_enrolled': true,
        },
    ],
  };

  @override
  Future<Response> get(String path, {Map<String, dynamic>? queryParameters}) async {
    if (path == '/teacher/attendance/session') {
      return Response(
        requestOptions: RequestOptions(path: path),
        statusCode: 200,
        data: {'data': _sessionPayload()},
      );
    }
    return Response(
      requestOptions: RequestOptions(path: path),
      statusCode: 200,
      data: {'data': [_schedulePayload()]},
    );
  }

  @override
  Future<Response> post(String path, {dynamic data, Map<String, dynamic>? queryParameters}) async {
    final body = Map<String, dynamic>.from(data as Map);
    posts.add((path, body));
    if (path == '/teacher/attendance/start') {
      confirmedAt = '06:55:00';
      return Response(
        requestOptions: RequestOptions(path: path),
        statusCode: 201,
        data: {
          'status': 'success',
          'message': 'Kehadiran Anda tercatat.',
          'data': {'status': 'Hadir', 'confirmed_at': confirmedAt},
        },
      );
    }
    if (path == '/teacher/attendance/cancel-start') {
      confirmedAt = null;
      return Response(
        requestOptions: RequestOptions(path: path),
        statusCode: 200,
        data: {
          'status': 'success',
          'message': 'Konfirmasi mulai mengajar dibatalkan.',
          'data': {'status': 'Belum_Konfirmasi', 'confirmed_at': null},
        },
      );
    }
    return Response(requestOptions: RequestOptions(path: path), statusCode: 200, data: {'status': 'success'});
  }
}

TeacherSchedule _sampleSchedule({String? confirmedAt}) => TeacherSchedule.fromJson({
  'id': 12,
  'class_id': 3,
  'class_name': '8-A',
  'subject_id': 2,
  'subject_name': 'Matematika',
  'day_of_week': 'Senin',
  'start_time': '07:00',
  'end_time': '08:00',
  'is_substitute': false,
  'teacher_attendance_status': confirmedAt == null ? 'Belum_Konfirmasi' : 'Hadir',
  'confirmed_at': confirmedAt,
  'exception': null,
});

void main() {
  setUpAll(() async {
    await initializeDateFormatting('id_ID');
  });

  testWidgets('TeachingConfirmationScreen menampilkan dialog konfirmasi sebelum mulai mengajar', (
    tester,
  ) async {
    final api = _FakeSessionApi(confirmedAt: null);
    final provider = TeacherProvider(api: api);

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: provider,
        child: MaterialApp(
          home: TeachingConfirmationScreen(
            schedule: _sampleSchedule(),
            now: DateTime(2026, 11, 23, 7, 10),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Konfirmasi Mulai Mengajar'));
    await tester.pumpAndSettle();

    // Dialog muncul, API belum dipanggil.
    expect(find.text('Mulai Mengajar?'), findsOneWidget);
    expect(api.posts, isEmpty);

    // Batal pada dialog tidak mengirim request ke server.
    await tester.tap(find.text('Batal'));
    await tester.pumpAndSettle();
    expect(find.text('Mulai Mengajar?'), findsNothing);
    expect(api.posts, isEmpty);

    // Tekan lagi lalu setujui di dialog -> memanggil POST /teacher/attendance/start.
    await tester.tap(find.text('Konfirmasi Mulai Mengajar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ya, Mulai'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(api.posts.single.$1, '/teacher/attendance/start');
    expect(api.posts.single.$2, {'schedule_id': 12});
  });

  testWidgets('Tombol Batalkan mulai mengajar muncul bila belum ada siswa tercatat dan membatalkan sesi', (
    tester,
  ) async {
    final api = _FakeSessionApi(
      confirmedAt: '06:55:00',
      recordedStatuses: ['Belum_Absen', 'Belum_Absen'],
    );
    final provider = TeacherProvider(api: api);

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: provider,
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => ClassSessionScreen(
                        schedule: _sampleSchedule(confirmedAt: '06:55:00'),
                        api: api,
                      ),
                    ),
                  ),
                  child: const Text('Buka Sesi'),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Buka Sesi'));
    await tester.pumpAndSettle();

    expect(find.text('Batalkan mulai mengajar'), findsOneWidget);

    await tester.tap(find.text('Batalkan mulai mengajar'));
    await tester.pumpAndSettle();
    expect(find.text('Batalkan Mulai Mengajar?'), findsOneWidget);

    // Tekan Tidak -> belum dibatalkan.
    await tester.tap(find.text('Tidak'));
    await tester.pumpAndSettle();
    expect(api.posts, isEmpty);
    expect(find.text('Batalkan mulai mengajar'), findsOneWidget);

    // Tekan lagi lalu Ya, Batalkan -> memanggil endpoint dan kembali ke halaman sebelumnya.
    await tester.tap(find.text('Batalkan mulai mengajar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ya, Batalkan'));
    await tester.pumpAndSettle();

    expect(api.posts.single.$1, '/teacher/attendance/cancel-start');
    expect(api.posts.single.$2, {'schedule_id': 12});
    expect(find.text('Buka Sesi'), findsOneWidget);
  });

  testWidgets('Tombol Batalkan mulai mengajar disembunyikan jika sudah ada siswa tercatat', (
    tester,
  ) async {
    final api = _FakeSessionApi(
      confirmedAt: '06:55:00',
      recordedStatuses: ['Hadir', 'Belum_Absen'],
    );

    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => TeacherProvider(api: api),
        child: MaterialApp(
          home: ClassSessionScreen(
            schedule: _sampleSchedule(confirmedAt: '06:55:00'),
            api: api,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Scan Wajah Siswa'), findsOneWidget);
    expect(find.text('Batalkan mulai mengajar'), findsNothing);
  });
}
