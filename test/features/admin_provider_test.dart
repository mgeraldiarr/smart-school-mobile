import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_school_mobile/core/network/api_service.dart';
import 'package:smart_school_mobile/features/admin/providers/admin_provider.dart';

/// ApiService palsu: mencatat request dan membalas sesuai yang disiapkan tes.
class FakeApi extends ApiService {
  FakeApi() : super.forTesting();

  final posts = <String, dynamic>{};
  Object? getResponse;
  DioException? getError;
  DioException? postError;
  Completer<void>? postGate;

  Response<dynamic> _ok(String path, Object? data, [int status = 200]) =>
      Response(
        requestOptions: RequestOptions(path: path),
        statusCode: status,
        data: data,
      );

  @override
  Future<Response> get(
    String path, {
    Map<String, dynamic>? queryParameters,
  }) async {
    if (getError != null) throw getError!;
    return _ok(path, getResponse);
  }

  @override
  Future<Response> post(
    String path, {
    dynamic data,
    Map<String, dynamic>? queryParameters,
  }) async {
    posts[path] = data;
    await postGate?.future;
    if (postError != null) throw postError!;
    return _ok(path, {'status': 'success'}, 201);
  }

  @override
  Future<Response> delete(String path, {dynamic data}) async => _ok(path, {'status': 'success'});
}

List<List<double>> _samples() => List.generate(3, (_) => List.filled(192, 0.1));

void main() {
  late FakeApi api;
  late AdminProvider provider;

  setUp(() {
    api = FakeApi();
    provider = AdminProvider(api: api);
  });

  test('nextUnenrolled melewati yang sudah terdaftar dan berputar ke awal', () async {
    Map<String, dynamic> student(int id, bool enrolled) =>
        {'id': id, 'nis': '$id', 'full_name': 'Siswa $id', 'face_enrolled': enrolled};
    api.getResponse = {
      'data': [student(1, false), student(2, false), student(3, true), student(4, false)],
    };
    await provider.loadStudents(1);

    expect(provider.nextUnenrolled(2)?.id, 4);
    expect(provider.nextUnenrolled(4)?.id, 1);

    api.getResponse = {'data': [student(1, false), student(2, true)]};
    await provider.loadStudents(1);
    expect(provider.nextUnenrolled(1), isNull);
  });

  test('loadClasses mengisi daftar kelas', () async {
    api.getResponse = {
      'status': 'success',
      'data': [
        {'id': 3, 'name': '8-A', 'total_students': 30, 'face_enrolled': 24},
      ],
    };

    await provider.loadClasses();

    expect(provider.classes.single.name, '8-A');
    expect(provider.errorMessage, isNull);
    expect(provider.isLoading, isFalse);
  });

  test('loadStudents tanpa hasil: daftar kosong, bukan error', () async {
    api.getResponse = {'status': 'success', 'data': <dynamic>[]};

    await provider.loadStudents(3, search: 'zzz');

    expect(provider.students, isEmpty);
    expect(provider.errorMessage, isNull);
  });

  test('error server mengisi errorMessage', () async {
    api.getError = DioException(
      requestOptions: RequestOptions(path: '/admin/classes'),
      response: Response(
        requestOptions: RequestOptions(path: '/admin/classes'),
        statusCode: 500,
        data: {'message': 'Server bermasalah.'},
      ),
    );

    await provider.loadClasses();

    expect(provider.errorMessage, 'Server bermasalah.');
  });

  test('pindah kelas: daftar siswa kelas lama tidak ikut tampil', () async {
    api.getResponse = {
      'status': 'success',
      'data': [
        {'id': 1, 'nis': '1', 'full_name': 'Siswa Kelas A', 'face_enrolled': false},
      ],
    };
    await provider.loadStudents(1);
    expect(provider.students, isNotEmpty);

    api.getError = DioException(
      requestOptions: RequestOptions(path: '/admin/classes/2/students'),
    );
    await provider.loadStudents(2);

    expect(provider.students, isEmpty);
    expect(provider.errorMessage, isNotNull);
  });

  test('pencarian gagal: hasil lama dibuang, error tampil', () async {
    api.getResponse = {
      'status': 'success',
      'data': [
        {'id': 1, 'nis': '1', 'full_name': 'Ahmad', 'face_enrolled': false},
      ],
    };
    await provider.loadStudents(1);

    api.getError = DioException(
      requestOptions: RequestOptions(path: '/admin/classes/1/students'),
    );
    await provider.loadStudents(1, search: 'budi');

    expect(provider.students, isEmpty);
    expect(provider.errorMessage, isNotNull);
  });

  test('enroll mengirim versi model dan liveness', () async {
    final ok = await provider.enroll(21, _samples());

    expect(ok, isTrue);
    final body = api.posts['/admin/students/21/face-enrollment'] as Map;
    expect(body['model_version'], 'mobilefacenet-v1');
    expect(body['liveness_passed'], isTrue);
    expect((body['embeddings'] as List).length, 3);
  });

  test('wajah mirip siswa lain: tidak tersimpan sampai admin memastikan', () async {
    final options = RequestOptions(path: '/admin/students/21/face-enrollment');
    api.postError = DioException(
      requestOptions: options,
      response: Response(
        requestOptions: options,
        statusCode: 409,
        data: {
          'message': 'Wajah ini mirip dengan Budi Santoso (8-A). Data belum disimpan.',
          'data': {
            'matches': [
              {'student_id': 4, 'name': 'Budi Santoso', 'class': '8-A', 'similarity': 0.9312},
            ],
          },
        },
      ),
    );

    expect(await provider.enroll(21, _samples()), isFalse);
    expect(provider.duplicates.single.label, 'Budi Santoso (8-A), kemiripan 93%');
    expect((api.posts[options.path] as Map).containsKey('allow_duplicate'), isFalse);

    api.postError = null;
    expect(await provider.enroll(21, _samples(), allowDuplicate: true), isTrue);
    expect((api.posts[options.path] as Map)['allow_duplicate'], isTrue);
    expect(provider.duplicates, isEmpty);
  });

  test('enroll ditekan dua kali bersamaan: hanya satu request', () async {
    api.postGate = Completer<void>();

    final first = provider.enroll(21, _samples());
    final second = await provider.enroll(21, _samples());
    expect(provider.isSaving, isTrue);
    api.postGate!.complete();

    expect(second, isFalse);
    expect(await first, isTrue);
    expect(api.posts.length, 1);
    expect(provider.isSaving, isFalse);
  });

  test('deleteEnrollment berhasil', () async {
    expect(await provider.deleteEnrollment(21), isTrue);
  });
}
