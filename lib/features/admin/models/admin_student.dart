import 'admin_class_summary.dart';

/// Siswa di daftar pendaftaran wajah admin.
class AdminStudent {
  final int id;
  final String nis;
  final String fullName;
  final bool faceEnrolled;
  final DateTime? faceEnrolledAt;

  const AdminStudent({
    required this.id,
    required this.nis,
    required this.fullName,
    required this.faceEnrolled,
    this.faceEnrolledAt,
  });

  factory AdminStudent.fromJson(Map<String, dynamic> json) {
    final enrolledAt = json['face_enrolled_at']?.toString();
    return AdminStudent(
      id: parseInt(json['id']),
      nis: json['nis']?.toString() ?? '-',
      fullName: json['full_name']?.toString() ?? '-',
      faceEnrolled: json['face_enrolled'] == true,
      faceEnrolledAt: enrolledAt == null ? null : DateTime.tryParse(enrolledAt),
    );
  }
}
