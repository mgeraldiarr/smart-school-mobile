import 'package:flutter_test/flutter_test.dart';
import 'package:smart_school_mobile/features/teacher/models/teacher_profile_summary.dart';

void main() {
  test('membaca ringkasan profil guru dari server', () {
    final s = TeacherProfileSummary.fromJson({
      'homeroom_class': {'id': 3, 'name': '8-A'},
      'classes': ['8-A', '9-B'],
      'subjects': ['Matematika'],
      'lessons_per_week': 3,
      'minutes_per_week': 180,
    });

    expect(s.homeroomClass, '8-A');
    expect(s.classes, ['8-A', '9-B']);
    expect(s.subjects, ['Matematika']);
    expect(s.lessonsPerWeek, 3);
    expect(s.minutesPerWeek, 180);
  });

  test('guru tanpa wali kelas dan tanpa jadwal', () {
    final s = TeacherProfileSummary.fromJson({
      'homeroom_class': null,
      'classes': <dynamic>[],
      'subjects': <dynamic>[],
      'lessons_per_week': 0,
      'minutes_per_week': 0,
    });

    expect(s.homeroomClass, isNull);
    expect(s.classes, isEmpty);
    expect(s.subjectLabel, '-');
  });

  test('beberapa mapel digabung dengan koma', () {
    final s = TeacherProfileSummary.fromJson({
      'subjects': ['IPA', 'Matematika'],
    });

    expect(s.subjectLabel, 'IPA, Matematika');
  });
}
