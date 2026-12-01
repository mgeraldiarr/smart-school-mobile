import 'package:flutter_test/flutter_test.dart';
import 'package:smart_school_mobile/features/admin/models/admin_class_summary.dart';
import 'package:smart_school_mobile/features/admin/models/admin_student.dart';

void main() {
  test('AdminClassSummary membaca contoh kontrak, termasuk angka berbentuk string', () {
    final c = AdminClassSummary.fromJson({
      'id': 3,
      'name': '8-A',
      'total_students': '30',
      'face_enrolled': 24,
    });

    expect(c.id, 3);
    expect(c.name, '8-A');
    expect(c.totalStudents, 30);
    expect(c.faceEnrolled, 24);
  });

  test('AdminStudent membaca waktu terdaftar dengan zona +07:00', () {
    final s = AdminStudent.fromJson({
      'id': 21,
      'nis': '20260001',
      'full_name': 'Ahmad Rizki',
      'face_enrolled': true,
      'face_enrolled_at': '2026-11-20T09:12:00+07:00',
    });

    expect(s.id, 21);
    expect(s.fullName, 'Ahmad Rizki');
    expect(s.faceEnrolled, isTrue);
    expect(s.faceEnrolledAt, DateTime.utc(2026, 11, 20, 2, 12));
  });

  test('AdminStudent tanpa pendaftaran: faceEnrolledAt null', () {
    final s = AdminStudent.fromJson({
      'id': '22',
      'nis': 20260002,
      'full_name': 'Budi Santoso',
      'face_enrolled': false,
      'face_enrolled_at': null,
    });

    expect(s.id, 22);
    expect(s.nis, '20260002');
    expect(s.faceEnrolled, isFalse);
    expect(s.faceEnrolledAt, isNull);
  });
}
