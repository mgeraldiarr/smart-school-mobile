import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:smart_school_mobile/core/network/api_service.dart';
import 'package:smart_school_mobile/features/teacher/models/teacher_schedule.dart';
import 'package:smart_school_mobile/features/teacher/providers/teacher_provider.dart';
import 'package:smart_school_mobile/features/teacher/screens/teacher_schedule_screen.dart';

/// Satu pelajaran tiap hari; [cancelledDay] diliburkan.
class FakeApi extends ApiService {
  FakeApi({this.cancelledDay}) : super.forTesting();

  final String? cancelledDay;
  final queries = <Map<String, dynamic>?>[];

  @override
  Future<Response> get(String path, {Map<String, dynamic>? queryParameters}) async {
    queries.add(queryParameters);
    return Response(
      requestOptions: RequestOptions(path: path),
      statusCode: 200,
      data: {
        'data': [
          for (final (i, day) in TeacherProvider.schoolDays.indexed)
            {
              'id': i + 1,
              'class_id': 3,
              'class_name': '8-A',
              'subject_id': 2,
              'subject_name': 'Matematika',
              'day_of_week': day,
              'start_time': '07:00',
              'end_time': '08:00',
              'exception': day == cancelledDay ? {'type': 'libur', 'note': 'Hari Guru'} : null,
            },
        ],
      },
    );
  }
}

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

  test('tanggal minggu ini Senin sampai Sabtu; hari Minggu menampilkan minggu berikutnya', () {
    List<int> days(DateTime d) => TeacherProvider.weekDates(d).map((x) => x.day).toList();

    expect(days(DateTime(2026, 11, 23)), [23, 24, 25, 26, 27, 28]); // Senin
    expect(days(DateTime(2026, 11, 28, 23)), [23, 24, 25, 26, 27, 28]); // Sabtu malam
    expect(days(DateTime(2026, 11, 29)), [30, 1, 2, 3, 4, 5]); // Minggu, lintas bulan
  });

  test('jadwal mingguan meminta minggu yang ditampilkan dan membaca libur', () async {
    final api = FakeApi(cancelledDay: 'Rabu');
    final p = TeacherProvider(api: api);

    await p.loadWeekSchedules(now: DateTime(2026, 11, 26));

    expect(api.queries.single, {'week': '2026-11-23'});
    expect(p.weekSchedules['Rabu']!.single.cancellation!.label, 'Libur: Hari Guru');
    expect(p.weekSchedules['Senin']!.single.isCancelled, isFalse);
  });

  testWidgets('tab Jadwal menampilkan label dan keterangan libur', (tester) async {
    await initializeDateFormatting('id_ID');
    final today = TeacherProvider.schoolDays[TeacherProvider.schoolDayIndex(DateTime.now())];
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => TeacherProvider(api: FakeApi(cancelledDay: today)),
        child: const MaterialApp(home: TeacherScheduleScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Libur'), findsOneWidget);
    expect(find.text('Hari Guru'), findsOneWidget);

    // Hari lain tetap berjalan seperti biasa.
    await tester.tap(find.text(today == 'Selasa' ? 'Rab' : 'Sel'));
    await tester.pumpAndSettle();
    expect(find.text('Libur'), findsNothing);
    expect(find.text('Hari Guru'), findsNothing);
    expect(find.text('Matematika'), findsOneWidget);
  });
}
