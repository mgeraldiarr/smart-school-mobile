/// Satu kelas di beranda admin beserta progres pendaftaran wajahnya.
class AdminClassSummary {
  final int id;
  final String name;
  final int totalStudents;
  final int faceEnrolled;

  const AdminClassSummary({
    required this.id,
    required this.name,
    required this.totalStudents,
    required this.faceEnrolled,
  });

  /// 0.0 sampai 1.0, untuk progress bar.
  double get progress => totalStudents == 0 ? 0 : faceEnrolled / totalStudents;

  factory AdminClassSummary.fromJson(Map<String, dynamic> json) {
    return AdminClassSummary(
      id: parseInt(json['id']),
      name: json['name']?.toString() ?? '-',
      totalStudents: parseInt(json['total_students']),
      faceEnrolled: parseInt(json['face_enrolled']),
    );
  }
}

/// Angka dari server bisa berupa int atau string ("30"); selain itu dianggap 0.
int parseInt(dynamic value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse(value?.toString() ?? '') ?? 0;
}
