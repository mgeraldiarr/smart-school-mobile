import '../../face_recognition/face_math.dart';
import 'attendance_session.dart';

/// Siswa di galeri wajah satu jadwal, beserta status presensinya hari ini.
class GalleryStudent {
  final int id;
  final String nis;
  final String name;
  AttendanceStatus status;
  final List<List<double>> embeddings;

  GalleryStudent({
    required this.id,
    required this.nis,
    required this.name,
    required this.status,
    required this.embeddings,
  });

  factory GalleryStudent.fromJson(Map<String, dynamic> json) => GalleryStudent(
    id: (json['student_id'] as num).toInt(),
    nis: json['nis']?.toString() ?? '-',
    name: json['name']?.toString() ?? '-',
    status: AttendanceStatus.fromApi(json['status']?.toString()),
    embeddings: [
      for (final sample in json['embeddings'] as List<dynamic>? ?? const [])
        [for (final v in sample as List<dynamic>) (v as num).toDouble()],
    ],
  );
}

/// Hasil pencocokan satu foto. [similarity] selalu skor tertinggi, juga saat
/// tidak ada yang melewati batas, supaya guru tahu seberapa dekat hasilnya.
class FaceIdentification {
  final GalleryStudent? student;
  final double similarity;

  /// Semua siswa yang melewati batas, paling mirip dulu. Lebih dari satu
  /// berarti wajahnya tidak bisa dibedakan (misal kembar): guru yang memilih.
  final List<({GalleryStudent student, double similarity})> candidates;

  const FaceIdentification(this.student, this.similarity, {this.candidates = const []});

  bool get isAmbiguous => candidates.length > 1;
}

/// Respons GET /teacher/attendance/face-embeddings?schedule_id=.
class FaceGallery {
  final String modelVersion;
  final double threshold;
  final int totalStudents;
  final int notEnrolled;
  final List<GalleryStudent> students;

  const FaceGallery({
    required this.modelVersion,
    required this.threshold,
    required this.totalStudents,
    required this.notEnrolled,
    required this.students,
  });

  factory FaceGallery.fromJson(Map<String, dynamic> json) => FaceGallery(
    modelVersion: json['model_version']?.toString() ?? '',
    threshold: (json['threshold'] as num).toDouble(),
    totalStudents: (json['total_students'] as num?)?.toInt() ?? 0,
    notEnrolled: (json['not_enrolled'] as num?)?.toInt() ?? 0,
    students: [
      for (final s in json['students'] as List<dynamic>)
        GalleryStudent.fromJson(s as Map<String, dynamic>),
    ],
  );

  FaceIdentification identify(List<double> probe) {
    final ranked = FaceMatcher(threshold: threshold).rank(probe, {
      for (final s in students) '${s.id}': s.embeddings,
    });
    if (ranked.isEmpty) return const FaceIdentification(null, 0);
    final candidates = [
      for (final match in ranked)
        if (match.similarity >= threshold)
          (student: students.firstWhere((s) => '${s.id}' == match.personId), similarity: match.similarity),
    ];
    return FaceIdentification(candidates.firstOrNull?.student, ranked.first.similarity, candidates: candidates);
  }
}
