import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_school_mobile/core/network/api_service.dart';
import 'package:smart_school_mobile/features/attendance/models/attendance_session.dart';
import 'package:smart_school_mobile/features/attendance/models/face_gallery.dart';
import 'package:smart_school_mobile/features/attendance/providers/face_attendance_controller.dart';

/// Vektor satuan: 1 di posisi [hot], 0 di tempat lain.
List<double> unit(int hot, {int length = 4}) =>
    [for (var i = 0; i < length; i++) i == hot ? 1.0 : 0.0];

Map<String, dynamic> galleryJson() => {
  'schedule_id': 12,
  'model_version': 'mobilefacenet-v1',
  'threshold': 0.75,
  'total_students': 3,
  'not_enrolled': 1,
  'students': [
    {'student_id': 21, 'nis': '1', 'name': 'Ahmad', 'status': 'Belum_Absen', 'embeddings': [unit(0), unit(1)]},
    {'student_id': 22, 'nis': '2', 'name': 'Budi', 'status': 'Hadir', 'embeddings': [unit(2)]},
  ],
};

class FakeApi extends ApiService {
  FakeApi({this.postError}) : super.forTesting();

  final DioException? postError;
  final posts = <Map<String, dynamic>>[];

  @override
  Future<Response> get(String path, {Map<String, dynamic>? queryParameters}) async {
    expect(path, '/teacher/attendance/face-embeddings');
    expect(queryParameters, {'schedule_id': 12});
    return Response(requestOptions: RequestOptions(path: path), statusCode: 200, data: {'data': galleryJson()});
  }

  @override
  Future<Response> post(String path, {dynamic data, Map<String, dynamic>? queryParameters}) async {
    expect(path, '/attendance/face-scan');
    posts.add(Map<String, dynamic>.from(data as Map));
    if (postError != null) throw postError!;
    return Response(
      requestOptions: RequestOptions(path: path),
      statusCode: 201,
      data: {
        'status': 'success',
        'message': 'Presensi wajah berhasil. Ahmad telah tercatat hadir.',
        'data': {'student_name': 'Ahmad', 'status': 'Hadir', 'check_in_time': '07:31:12'},
      },
    );
  }
}

DioException conflict() {
  final options = RequestOptions(path: '/attendance/face-scan');
  return DioException(
    requestOptions: options,
    response: Response(
      requestOptions: options,
      statusCode: 409,
      data: {
        'status': 'error',
        'message': 'Siswa Ahmad sudah tercatat presensi sebelumnya pada pukul 07:05 WIB.',
        'data': {'student_name': 'Ahmad', 'status': 'Hadir', 'check_in_time': '07:05:00'},
      },
    ),
  );
}

void main() {
  group('FaceGallery', () {
    final gallery = FaceGallery.fromJson(galleryJson());

    test('dibaca dari server', () {
      expect(gallery.threshold, 0.75);
      expect(gallery.notEnrolled, 1);
      expect(gallery.students.map((s) => s.name), ['Ahmad', 'Budi']);
      expect(gallery.students.last.status, AttendanceStatus.hadir);
    });

    test('mengenali siswa dari sampel mana pun yang paling mirip', () {
      final result = gallery.identify(unit(1));

      expect(result.student?.id, 21);
      expect(result.similarity, closeTo(1.0, 1e-9));
    });

    test('dua siswa melewati batas: keduanya jadi pilihan guru, paling mirip dulu', () {
      final twins = FaceGallery.fromJson({
        ...galleryJson(),
        'students': [
          {'student_id': 21, 'nis': '1', 'name': 'Ahmad', 'status': 'Belum_Absen', 'embeddings': [[0.9, 0.436, 0, 0]]},
          {'student_id': 22, 'nis': '2', 'name': 'Budi', 'status': 'Belum_Absen', 'embeddings': [unit(0)]},
          {'student_id': 23, 'nis': '3', 'name': 'Citra', 'status': 'Belum_Absen', 'embeddings': [unit(2)]},
        ],
      });

      final result = twins.identify(unit(0));

      expect(result.isAmbiguous, isTrue);
      expect(result.candidates.map((c) => c.student.name), ['Budi', 'Ahmad']);
      expect(gallery.identify(unit(1)).isAmbiguous, isFalse);
    });

    test('di bawah batas tidak dikenali, tapi skor tertinggi tetap dilaporkan', () {
      // cos(unit(0), [0.7, 0, 0, 0.714]) ~= 0.70 < 0.75
      final result = gallery.identify([0.7, 0, 0, 0.714]);

      expect(result.student, isNull);
      expect(result.similarity, closeTo(0.70, 0.01));
    });

    test('galeri kosong tidak pernah cocok', () {
      final empty = FaceGallery.fromJson({...galleryJson(), 'students': <dynamic>[]});

      expect(empty.identify(unit(0)).student, isNull);
      expect(empty.identify(unit(0)).similarity, 0);
    });
  });

  group('FaceAttendanceController', () {
    test('model berbeda dengan aplikasi ditolak saat memuat', () async {
      final c = FaceAttendanceController(scheduleId: 12, api: FakeApi(), appModelVersion: 'model-baru');
      await c.load();

      expect(c.gallery, isNull);
      expect(c.errorMessage, contains('Versi model wajah'));
    });

    test('kirim skor kemiripan, lalu status siswa di galeri jadi Hadir', () async {
      final api = FakeApi();
      final c = FaceAttendanceController(scheduleId: 12, api: api);
      await c.load();
      final ahmad = c.gallery!.students.first;

      final result = await c.submit(ahmad, 0.8123);

      expect(api.posts.single, {'student_id': 21, 'schedule_id': 12, 'confidence_score': 0.8123});
      expect(result.outcome, ScanOutcome.recorded);
      expect(result.checkInTime, '07.31');
      expect(c.gallery!.students.first.status, AttendanceStatus.hadir);
    });

    test('409 dilaporkan sebagai sudah tercatat beserta jam aslinya', () async {
      final c = FaceAttendanceController(scheduleId: 12, api: FakeApi(postError: conflict()));
      await c.load();

      final result = await c.submit(c.gallery!.students.first, 0.9);

      expect(result.outcome, ScanOutcome.alreadyRecorded);
      expect(result.checkInTime, '07.05');
      expect(result.message, contains('sudah tercatat'));
      expect(c.gallery!.students.first.status, AttendanceStatus.hadir);
    });
  });
}
