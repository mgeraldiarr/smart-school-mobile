import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:smart_school_mobile/core/network/api_service.dart';
import 'package:smart_school_mobile/features/parent/providers/parent_provider.dart';
import 'package:smart_school_mobile/features/parent/screens/parent_schedule_screen.dart';
import 'package:smart_school_mobile/features/teacher/providers/teacher_provider.dart';

/// Dua pelajaran tiap hari. Pada [cancelledDay], [cancelled] pelajaran pertama ditiadakan.
class FakeApi extends ApiService {
  FakeApi({required this.cancelledDay, this.cancelled = 2}) : super.forTesting();

  final String cancelledDay;
  final int cancelled;
  final queries = <Map<String, dynamic>?>[];

  @override
  Future<Response> get(String path, {Map<String, dynamic>? queryParameters}) async {
    queries.add(queryParameters);
    return Response(
      requestOptions: RequestOptions(path: path),
      statusCode: 200,
      data: {
        'data': {
          'class': '8-A',
          'days': [
            for (final day in TeacherProvider.schoolDays)
              {
                'day': day,
                'schedules': [
                  for (final (i, subject) in ['Matematika', 'IPA'].indexed)
                    {
                      'subject_name': subject,
                      'teacher_name': 'Bu Dewi',
                      'start_time': '0${7 + i}:00',
                      'end_time': '0${8 + i}:00',
                      'exception': day == cancelledDay && i < cancelled ? {'type': 'libur', 'note': 'Hari Guru'} : null,
                    },
                ],
              },
          ],
        },
      },
    );
  }
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  final today = TeacherProvider.schoolDays[TeacherProvider.schoolDayIndex(DateTime.now())];

  Future<void> pumpScreen(WidgetTester tester, FakeApi api) async {
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => ParentProvider(api: api),
        child: const MaterialApp(home: ParentScheduleScreen()),
      ),
    );
    await tester.pumpAndSettle();
  }

  test('meminta minggu yang ditampilkan dan membaca libur', () async {
    final api = FakeApi(cancelledDay: 'Rabu');
    final p = ParentProvider(api: api);

    await p.loadSchedule(now: DateTime(2026, 11, 29)); // Minggu: minggu berikutnya

    expect(api.queries.single, {'week': '2026-11-30'});
    expect(p.schedule!.lessonsOn('Rabu').first.cancellation!.label, 'Libur: Hari Guru');
    expect(p.schedule!.lessonsOn('Senin').first.isCancelled, isFalse);
  });

  testWidgets('hari libur penuh ditandai di pilihan hari dan tiap pelajaran', (tester) async {
    await pumpScreen(tester, FakeApi(cancelledDay: today));

    expect(find.text('Libur'), findsOneWidget);
    expect(find.text('2 mapel'), findsNWidgets(5));
    expect(find.text('Libur: Hari Guru'), findsNWidgets(2));
  });

  testWidgets('sebagian ditiadakan: hari tetap menampilkan jumlah mapel', (tester) async {
    await pumpScreen(tester, FakeApi(cancelledDay: today, cancelled: 1));

    expect(find.text('Libur'), findsNothing);
    expect(find.text('2 mapel'), findsNWidgets(6));
    expect(find.text('Libur: Hari Guru'), findsOneWidget);
  });

  testWidgets('dimuat ulang saat aplikasi dibuka kembali', (tester) async {
    final api = FakeApi(cancelledDay: today);
    await pumpScreen(tester, api);
    expect(api.queries, hasLength(1));

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();

    expect(api.queries, hasLength(2));
  });
}
