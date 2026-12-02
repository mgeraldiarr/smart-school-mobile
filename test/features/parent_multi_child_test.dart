import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_school_mobile/core/constants/api_constants.dart';
import 'package:smart_school_mobile/core/network/api_service.dart';
import 'package:smart_school_mobile/features/parent/models/parent_profile.dart';
import 'package:smart_school_mobile/features/parent/providers/parent_provider.dart';

Map<String, dynamic> statusFor(String name) => {
  'student': {'name': name, 'nis': '1', 'class': '8-A'},
  'date_info': {'live_status': 'Belum Hadir'},
  'schedules_today': <dynamic>[],
};

/// Mencatat query tiap request. Respons student-status bisa ditahan untuk
/// mensimulasikan jaringan lambat.
class FakeApi extends ApiService {
  FakeApi() : super.forTesting();

  final queries = <String, List<Map<String, dynamic>?>>{};
  Completer<void>? hold;

  @override
  Future<Response> get(String path, {Map<String, dynamic>? queryParameters}) async {
    queries.putIfAbsent(path, () => []).add(queryParameters);
    final id = queryParameters?['student_id'];
    final data = switch (path) {
      ApiConstants.studentStatus => statusFor(id == 2 ? 'Bunga' : 'Ahmad'),
      ApiConstants.studentGrades => {'student': <String, dynamic>{}, 'summary': <String, dynamic>{}, 'grades_by_subject': <dynamic>[]},
      ApiConstants.attendanceRecap => {'month': '2026-11', 'summary': <String, dynamic>{}, 'days': <dynamic>[]},
      _ => {'class': '8-A', 'days': <dynamic>[]},
    };
    if (path == ApiConstants.studentStatus && id == null && hold != null) await hold!.future;
    return Response(requestOptions: RequestOptions(path: path), statusCode: 200, data: {'data': data});
  }
}

void main() {
  test('respons login: daftar children, anak awal = NIS login', () {
    final profile = ParentProfile.fromUserData({
      'parent': {'id': 1, 'full_name': 'Budi'},
      'student': {'id': 2, 'nis': '222', 'full_name': 'Bunga', 'class': '7-B'},
      'children': [
        {'id': 1, 'nis': '111', 'full_name': 'Ahmad', 'class': '9-A'},
        {'id': 2, 'nis': '222', 'full_name': 'Bunga', 'class': '7-B'},
      ],
    });

    expect(profile.hasManyChildren, isTrue);
    expect(profile.children.map((c) => c.id), [1, 2]);
    expect(profile.childById(null)!.fullName, 'Bunga');
    expect(profile.childById(1)!.className, '9-A');
  });

  test('respons /auth/me: profile.students dipakai sebagai daftar anak', () {
    final profile = ParentProfile.fromUserData({
      'profile': {
        'id': 1,
        'full_name': 'Budi',
        'students': [
          {'id': 5, 'nis': '555', 'full_name': 'Citra', 'school_class': {'name': '8-C'}},
        ],
      },
    });

    expect(profile.hasManyChildren, isFalse);
    expect(profile.children.single.className, '8-C');
  });

  test('akun lama tanpa daftar anak: tetap satu anak dari login', () {
    final profile = ParentProfile.fromUserData({
      'student': {'nis': '111', 'full_name': 'Ahmad', 'class': '9-A'},
    });
    expect(profile.children.single.fullName, 'Ahmad');
  });

  test('ganti anak: semua request membawa student_id dan data lama dibuang', () async {
    final api = FakeApi();
    final provider = ParentProvider(api: api);
    await provider.loadDashboard();
    await provider.loadSchedule();
    expect(api.queries[ApiConstants.studentStatus]!.single, {});

    await provider.selectChild(2);

    expect(provider.today!.name, 'Bunga');
    for (final path in [
      ApiConstants.studentStatus,
      ApiConstants.studentGrades,
      ApiConstants.attendanceRecap,
      ApiConstants.parentSchedules,
    ]) {
      expect(api.queries[path]!.last!['student_id'], 2, reason: path);
    }
  });

  test('respons anak sebelumnya yang telat datang tidak menimpa anak baru', () async {
    final api = FakeApi()..hold = Completer<void>();
    final provider = ParentProvider(api: api);

    final slow = provider.loadToday(); // anak awal, tertahan
    await provider.selectChild(2);
    api.hold!.complete();
    await slow;

    expect(provider.today!.name, 'Bunga');
  });
}
