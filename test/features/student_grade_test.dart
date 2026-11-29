import 'package:flutter_test/flutter_test.dart';
import 'package:smart_school_mobile/features/teacher/models/student_grade.dart';
import 'package:smart_school_mobile/features/teacher/models/teacher_schedule.dart';

GradeEntry entry(int studentId, AssessmentType type, double score, {int id = 0}) => GradeEntry(
  id: id,
  studentId: studentId,
  type: type,
  title: '${type.label} 1',
  score: score,
  date: DateTime(2026, 11, 20),
);

TeacherSchedule schedule(int classId, String className, int subjectId, String subject) =>
    TeacherSchedule(
      id: classId * 10 + subjectId,
      classId: classId,
      className: className,
      subjectId: subjectId,
      subjectName: subject,
      dayOfWeek: 'Senin',
      startTime: '07:00',
      endTime: '08:00',
    );

void main() {
  test('format angka Indonesia dan predikat', () {
    expect(formatScore(87.5), '87,5');
    expect(formatScore(88), '88');
    expect(GradePredicate.fromAverage(85), GradePredicate.a);
    expect(GradePredicate.fromAverage(84.5), GradePredicate.b);
    expect(GradePredicate.fromAverage(10), GradePredicate.d);
  });

  test('validasi nilai 0-100', () {
    expect(isValidScore(0), isTrue);
    expect(isValidScore(100), isTrue);
    expect(isValidScore(100.5), isFalse);
    expect(isValidScore(-1), isFalse);
    expect(isValidScore(null), isFalse);
  });

  test('GradeEntry membaca respons /teacher/grades', () {
    final e = GradeEntry.fromJson({
      'id': 5,
      'student_id': '21',
      'assessment_type': 'UTS',
      'title': 'UTS Ganjil',
      'score': '88.5',
      'teacher_notes': null,
      'assessment_date': '2026-11-20',
    });

    expect(e.id, 5);
    expect(e.studentId, 21);
    expect(e.type, AssessmentType.uts);
    expect(e.score, 88.5);
    expect(e.date, DateTime(2026, 11, 20));
  });

  test('payload simpan berisi kelas, mapel, jenis, judul, skor, tanggal', () {
    final payload = entry(21, AssessmentType.tugas, 90).toPayload(classId: 3, subjectId: 4);

    expect(payload, {
      'student_id': 21,
      'class_id': 3,
      'subject_id': 4,
      'assessment_type': 'Tugas',
      'title': 'Tugas 1',
      'score': 90.0,
      'teacher_notes': null,
      'assessment_date': '2026-11-20',
    });
  });

  test('kelas & mapel yang diampu diambil dari jadwal, tanpa duplikat', () {
    final list = TeachingAssignment.fromSchedules([
      schedule(2, '9-B', 1, 'Matematika'),
      schedule(1, '8-A', 1, 'Matematika'),
      schedule(1, '8-A', 1, 'Matematika'), // Senin & Rabu: sama.
      schedule(1, '8-A', 2, 'IPA'),
    ]);

    expect(list.map((a) => a.label), ['8-A · IPA', '8-A · Matematika', '9-B · Matematika']);
  });

  test('rekap per siswa: rata-rata per jenis dan nilai akhir', () {
    final summary = StudentGradeSummary(studentId: 21, name: 'Ahmad', nis: '1', entries: [
      entry(21, AssessmentType.tugas, 80),
      entry(21, AssessmentType.tugas, 90),
      entry(21, AssessmentType.uts, 70),
    ]);

    expect(summary.averageOf(AssessmentType.tugas), 85);
    expect(summary.averageOf(AssessmentType.uts), 70);
    expect(summary.averageOf(AssessmentType.uas), isNull);
    expect(summary.finalAverage, 77.5); // rata-rata dari jenis yang sudah ada nilainya
  });

  test('rekap kelas: siswa tanpa nilai tetap tampil', () {
    final rows = StudentGradeSummary.forClass(
      students: [(id: 21, name: 'Ahmad', nis: '1'), (id: 22, name: 'Budi', nis: '2')],
      grades: [entry(21, AssessmentType.uas, 90)],
    );

    expect(rows.map((r) => r.name), ['Ahmad', 'Budi']);
    expect(rows.first.finalAverage, 90);
    expect(rows.last.entries, isEmpty);
    expect(rows.last.finalAverage, isNull);
  });
}
