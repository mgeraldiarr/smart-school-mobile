import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_school_mobile/core/network/api_service.dart';
import 'package:smart_school_mobile/features/teacher/models/student_grade.dart';
import 'package:smart_school_mobile/features/teacher/providers/grade_provider.dart';

class FakeApi extends ApiService {
  FakeApi() : super.forTesting();

  final calls = <String>[];
  Object? postBody;
  bool failPost = false;

  Response<dynamic> _ok(String path, Object? data) =>
      Response(requestOptions: RequestOptions(path: path), statusCode: 200, data: data);

  @override
  Future<Response> get(String path, {Map<String, dynamic>? queryParameters}) async {
    calls.add('GET $path');
    if (path == '/teacher/schedules') {
      return _ok(path, {
        'data': [
          {'id': 1, 'class_id': 3, 'class_name': '8-A', 'subject_id': 4, 'subject_name': 'Matematika',
           'day_of_week': 'Senin', 'start_time': '07:00', 'end_time': '08:00'},
        ],
      });
    }
    if (path == '/teacher/classes/3/students') {
      return _ok(path, {
        'data': [
          {'id': 21, 'nis': '20260001', 'full_name': 'Ahmad Rizki'},
        ],
      });
    }
    if (path == '/teacher/grades') {
      expect(queryParameters, {'class_id': 3, 'subject_id': 4});
      return _ok(path, {
        'data': [
          {'id': 9, 'student_id': 21, 'assessment_type': 'UTS', 'title': 'UTS', 'score': 80,
           'assessment_date': '2026-11-20'},
        ],
      });
    }
    throw StateError('unexpected $path');
  }

  @override
  Future<Response> post(String path, {dynamic data, Map<String, dynamic>? queryParameters}) async {
    calls.add('POST $path');
    postBody = data;
    if (failPost) {
      throw DioException(
        requestOptions: RequestOptions(path: path),
        response: Response(
          requestOptions: RequestOptions(path: path),
          statusCode: 403,
          data: {'message': 'Anda tidak mengajar mata pelajaran ini di kelas tersebut.'},
        ),
      );
    }
    return _ok(path, {'status': 'success'});
  }
}

void main() {
  late FakeApi api;
  late GradeProvider provider;

  setUp(() {
    api = FakeApi();
    provider = GradeProvider(api: api);
  });

  test('memuat kelas+mapel dari jadwal lalu rekap nilai kelas pertama', () async {
    await provider.load();

    expect(provider.assignments.single.label, '8-A · Matematika');
    expect(provider.selected?.classId, 3);
    expect(provider.rows.single.name, 'Ahmad Rizki');
    expect(provider.rows.single.averageOf(AssessmentType.uts), 80);
    expect(provider.errorMessage, isNull);
  });

  test('simpan nilai baru mengirim kelas & mapel terpilih lalu memuat ulang', () async {
    await provider.load();
    api.calls.clear();

    final ok = await provider.save(GradeEntry(
      id: 0, studentId: 21, type: AssessmentType.tugas, title: 'Tugas 1', score: 90,
      date: DateTime(2026, 11, 28),
    ));

    expect(ok, isTrue);
    expect((api.postBody as Map)['class_id'], 3);
    expect((api.postBody as Map)['subject_id'], 4);
    expect(api.calls, contains('GET /teacher/grades'));
  });

  test('simpan gagal: pesan server diteruskan', () async {
    await provider.load();
    api.failPost = true;

    final ok = await provider.save(GradeEntry(
      id: 0, studentId: 21, type: AssessmentType.tugas, title: 'Tugas 1', score: 90,
      date: DateTime(2026, 11, 28),
    ));

    expect(ok, isFalse);
    expect(provider.errorMessage, 'Anda tidak mengajar mata pelajaran ini di kelas tersebut.');
  });
}
