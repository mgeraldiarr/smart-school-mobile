import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:smart_school_mobile/core/constants/api_constants.dart';
import 'package:smart_school_mobile/core/network/api_service.dart';
import 'package:smart_school_mobile/features/attendance/models/attendance_session.dart';
import 'package:smart_school_mobile/features/attendance/models/face_gallery.dart';
import 'package:smart_school_mobile/features/attendance/providers/face_attendance_controller.dart';
import 'package:smart_school_mobile/features/attendance/screens/attendance_verification_screen.dart';
import 'package:smart_school_mobile/features/attendance/screens/teaching_confirmation_screen.dart';
import 'package:smart_school_mobile/features/auth/providers/auth_provider.dart';
import 'package:smart_school_mobile/features/notifications/providers/notification_provider.dart';
import 'package:smart_school_mobile/features/parent/providers/parent_provider.dart';
import 'package:smart_school_mobile/features/parent/screens/parent_dashboard_screen.dart';
import 'package:smart_school_mobile/features/questions/providers/question_provider.dart';
import 'package:smart_school_mobile/features/teacher/models/teacher_schedule.dart';

/// Nama panjang di HP kecil tidak boleh membuat tampilan meluber. Overflow
/// membuat tes widget gagal dengan sendirinya.
const _teacher = 'Muhammad Geraldi Arisyi Pratama, S.Pd., M.Kom.';
const _student = 'Farizzi Rafli Hakim Nasution Siregar';

final _schedule = TeacherSchedule(
  id: 1,
  classId: 1,
  className: '7-B Unggulan',
  subjectId: 1,
  subjectName: 'Pendidikan Pancasila dan Kewarganegaraan',
  dayOfWeek: 'Senin',
  startTime: '07:00',
  endTime: '08:00',
);

class _FakeApi extends ApiService {
  _FakeApi() : super.forTesting();

  @override
  Future<Response> get(String path, {Map<String, dynamic>? queryParameters}) async => Response(
    requestOptions: RequestOptions(path: path),
    data: {
      'data': switch (path) {
        ApiConstants.studentStatus => {
          'student': {'id': 1, 'name': _student, 'nis': '20241002', 'class': '7-B', 'homeroom_teacher': _teacher},
          'date_info': {'live_status': 'Pelajaran belum dimulai'},
          'schedules_today': <dynamic>[],
        },
        _ => <String, dynamic>{},
      },
    },
  );
}

class _ParentAuth extends AuthProvider {
  @override
  String? get userRole => 'parent';

  @override
  Map<String, dynamic>? get userData => {
    'profile': {
      'id': 1,
      'students': [
        {'id': 1, 'full_name': _student, 'nis': '20241002', 'class_name': '7-B'},
        {'id': 2, 'full_name': 'Siti', 'nis': '20241003', 'class_name': '8-A'},
      ],
    },
  };
}

void main() {
  setUpAll(() => initializeDateFormatting('id_ID'));

  Future<void> pump(WidgetTester tester, Widget screen) async {
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final api = _FakeApi();
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AuthProvider>(create: (_) => _ParentAuth()),
          ChangeNotifierProvider(create: (_) => ParentProvider(api: api)),
          ChangeNotifierProvider(create: (_) => NotificationProvider(api: api)),
          ChangeNotifierProvider(create: (_) => QuestionProvider(api: api)),
        ],
        child: MaterialApp(home: Scaffold(body: screen)),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('kartu anak di beranda wali: status panjang dan Ganti anak tetap muat', (tester) async {
    await pump(tester, const ParentDashboardScreen());

    expect(find.text(_student), findsOneWidget);
    expect(find.text('Pelajaran belum dimulai'), findsOneWidget);
    expect(find.text('Ganti anak'), findsOneWidget);
  });

  testWidgets('konfirmasi mengajar: nama mapel panjang turun baris', (tester) async {
    await pump(tester, TeachingConfirmationScreen(schedule: _schedule, now: DateTime(2026, 12, 14, 7)));

    expect(find.text(_schedule.subjectName), findsWidgets);
  });

  testWidgets('verifikasi wajah: nama siswa dan mapel panjang turun baris', (tester) async {
    await pump(
      tester,
      AttendanceVerificationScreen(
        schedule: _schedule,
        controller: FaceAttendanceController(scheduleId: 1, api: _FakeApi()),
        student: GalleryStudent(
          id: 1,
          nis: '20241002',
          name: _student,
          status: AttendanceStatus.belumAbsen,
          embeddings: const [],
        ),
        similarity: 0.9,
        facePhoto: base64Decode(
          'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
        ),
        detectedAt: DateTime(2026, 12, 14, 7, 5),
      ),
    );

    expect(find.text(_student), findsWidgets);
  });
}
