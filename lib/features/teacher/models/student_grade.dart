import 'package:intl/intl.dart';

import 'teacher_schedule.dart';

/// Nilai per asesmen (keputusan tim no. 7): setiap nilai punya jenis
/// (Tugas/UTS/UAS), judul, skor 0-100, dan tanggal.

const double minScore = 0;
const double maxScore = 100;

bool isValidScore(num? score) => score != null && score >= minScore && score <= maxScore;

enum AssessmentType {
  tugas('Tugas'),
  uts('UTS'),
  uas('UAS');

  /// Nilai enum di backend (`assessment_type`).
  final String label;

  const AssessmentType(this.label);

  static AssessmentType fromLabel(String? value) =>
      values.firstWhere((t) => t.label == value, orElse: () => tugas);
}

/// Satu nilai dari GET /teacher/grades.
class GradeEntry {
  final int id; // 0 = belum tersimpan
  final int studentId;
  final AssessmentType type;
  final String title;
  final double score;
  final String? notes;
  final DateTime date;

  const GradeEntry({
    required this.id,
    required this.studentId,
    required this.type,
    required this.title,
    required this.score,
    required this.date,
    this.notes,
  });

  factory GradeEntry.fromJson(Map<String, dynamic> json) {
    return GradeEntry(
      id: _toInt(json['id']),
      studentId: _toInt(json['student_id']),
      type: AssessmentType.fromLabel(json['assessment_type']?.toString()),
      title: json['title']?.toString() ?? '-',
      score: num.tryParse('${json['score']}')?.toDouble() ?? 0,
      notes: json['teacher_notes']?.toString(),
      date: DateTime.tryParse('${json['assessment_date']}') ?? DateTime.now(),
    );
  }

  /// Body POST /teacher/grades (nilai baru).
  Map<String, dynamic> toPayload({required int classId, required int subjectId}) => {
    'student_id': studentId,
    'class_id': classId,
    'subject_id': subjectId,
    'assessment_type': type.label,
    'title': title,
    'score': score,
    'teacher_notes': notes,
    'assessment_date': DateFormat('yyyy-MM-dd').format(date),
  };

  /// Body PUT /teacher/grades/{id} (jenis tidak bisa diubah di backend).
  Map<String, dynamic> toUpdatePayload() => {
    'title': title,
    'score': score,
    'teacher_notes': notes,
    'assessment_date': DateFormat('yyyy-MM-dd').format(date),
  };
}

/// Pasangan kelas + mapel yang diajar guru (dari jadwal yang diatur admin).
class TeachingAssignment {
  final int classId;
  final String className;
  final int subjectId;
  final String subjectName;

  const TeachingAssignment({
    required this.classId,
    required this.className,
    required this.subjectId,
    required this.subjectName,
  });

  String get label => '$className · $subjectName';

  /// Unik per kelas+mapel, diurutkan berdasarkan nama kelas lalu mapel.
  static List<TeachingAssignment> fromSchedules(Iterable<TeacherSchedule> schedules) {
    final unique = <String, TeachingAssignment>{};
    for (final s in schedules) {
      unique['${s.classId}-${s.subjectId}'] ??= TeachingAssignment(
        classId: s.classId,
        className: s.className,
        subjectId: s.subjectId,
        subjectName: s.subjectName,
      );
    }
    return unique.values.toList()..sort((a, b) => a.label.compareTo(b.label));
  }

  @override
  bool operator ==(Object other) =>
      other is TeachingAssignment && other.classId == classId && other.subjectId == subjectId;

  @override
  int get hashCode => Object.hash(classId, subjectId);
}

/// Rekap nilai satu siswa untuk satu kelas+mapel.
class StudentGradeSummary {
  final int studentId;
  final String name;
  final String nis;
  final List<GradeEntry> entries;

  const StudentGradeSummary({
    required this.studentId,
    required this.name,
    required this.nis,
    required this.entries,
  });

  /// Rata-rata satu jenis asesmen; null bila belum ada nilainya.
  double? averageOf(AssessmentType type) {
    final scores = [for (final e in entries) if (e.type == type) e.score];
    if (scores.isEmpty) return null;
    return scores.reduce((a, b) => a + b) / scores.length;
  }

  /// Rata-rata dari jenis yang sudah ada nilainya; null bila belum ada sama sekali.
  double? get finalAverage {
    final averages = [
      for (final t in AssessmentType.values) ?averageOf(t),
    ];
    if (averages.isEmpty) return null;
    return averages.reduce((a, b) => a + b) / averages.length;
  }

  /// Semua siswa kelas (termasuk yang belum punya nilai), urut sesuai daftar siswa.
  static List<StudentGradeSummary> forClass({
    required List<({int id, String name, String nis})> students,
    required List<GradeEntry> grades,
  }) {
    return [
      for (final s in students)
        StudentGradeSummary(
          studentId: s.id,
          name: s.name,
          nis: s.nis,
          entries: [for (final g in grades) if (g.studentId == s.id) g]
            ..sort((a, b) => b.date.compareTo(a.date)),
        ),
    ];
  }
}

/// Predikat dari nilai rata-rata. Ambang batas di satu tempat agar mudah
/// disesuaikan dengan aturan sekolah.
enum GradePredicate {
  a('A', 'Sangat Baik', 85),
  b('B', 'Baik', 75),
  c('C', 'Cukup', 65),
  d('D', 'Perlu Bimbingan', 0);

  final String letter;
  final String description;
  final double minAverage;

  const GradePredicate(this.letter, this.description, this.minAverage);

  static GradePredicate fromAverage(double average) =>
      values.firstWhere((p) => average >= p.minAverage, orElse: () => d);
}

/// 87.5 -> "87,5", 88.0 -> "88" (format angka Indonesia).
String formatScore(double value) => NumberFormat('0.#', 'id_ID').format(value);

int _toInt(dynamic value) {
  if (value is num) return value.round();
  return num.tryParse(value?.toString() ?? '')?.round() ?? 0;
}
