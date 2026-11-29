import 'package:flutter_test/flutter_test.dart';
import 'package:smart_school_mobile/features/teacher/models/teacher_schedule.dart';
import 'package:smart_school_mobile/features/teacher/providers/teacher_provider.dart';

TeacherSchedule schedule(int id, String day, String start, String end) =>
    TeacherSchedule(
      id: id,
      classId: 1,
      className: '8-A',
      subjectId: 1,
      subjectName: 'Matematika',
      dayOfWeek: day,
      startTime: start,
      endTime: end,
    );

void main() {
  test('jadwal dikelompokkan Senin sampai Sabtu dan diurutkan per jam', () {
    final week = TeacherProvider.groupByDay([
      schedule(1, 'Senin', '09:15', '10:45'),
      schedule(2, 'Rabu', '07:00', '08:00'),
      schedule(3, 'Senin', '07:30', '09:00'),
    ]);

    expect(week.keys, ['Senin', 'Selasa', 'Rabu', 'Kamis', 'Jumat', 'Sabtu']);
    expect(week['Senin']!.map((s) => s.id), [3, 1]);
    expect(week['Selasa'], isEmpty);
    expect(week['Rabu']!.single.id, 2);
  });

  test('hari tidak dikenal diabaikan, tidak membuat crash', () {
    final week = TeacherProvider.groupByDay([schedule(1, 'Minggu', '07:00', '08:00')]);

    expect(week.values.every((list) => list.isEmpty), isTrue);
  });

  test('indeks hari ini: Senin 0, Sabtu 5, Minggu jatuh ke Senin', () {
    expect(TeacherProvider.schoolDayIndex(DateTime(2026, 11, 23)), 0); // Senin
    expect(TeacherProvider.schoolDayIndex(DateTime(2026, 11, 28)), 5); // Sabtu
    expect(TeacherProvider.schoolDayIndex(DateTime(2026, 11, 29)), 0); // Minggu
  });
}
