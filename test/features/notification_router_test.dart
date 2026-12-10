import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_school_mobile/features/notifications/notification_router.dart';

/// Kerangka tab tiruan: tab 0 Beranda, 1 Jadwal. Tidak punya tab nilai.
class _Shell extends StatefulWidget {
  const _Shell();

  @override
  State<_Shell> createState() => _ShellState();
}

class _ShellState extends State<_Shell> with NotificationTabs {
  int tab = 0;
  NotificationOpen? opened;
  int? question;

  @override
  void openQuestion(int id) => setState(() => question = id);

  @override
  int? tabFor(NotificationDestination destination) =>
      destination == NotificationDestination.schedule ? 1 : null;

  @override
  void onNotificationOpen(NotificationOpen request) => opened = request;

  @override
  void selectTab(int index) => setState(() => tab = index);

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Column(
      children: [
        Text('tab $tab'),
        TextButton(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const Scaffold(body: Text('pusat notifikasi'))),
          ),
          child: const Text('buka'),
        ),
      ],
    ),
  );
}

void main() {
  tearDown(() => NotificationRouter.pending.value = null);

  group('NotificationRouter.resolve', () {
    test('memetakan jenis notifikasi ke tab tujuan', () {
      NotificationDestination? of(String type) => NotificationRouter.resolve(type, const {})?.destination;

      expect(of('student_attendance'), NotificationDestination.attendance);
      expect(of('student_absent'), NotificationDestination.attendance);
      expect(of('grade_posted'), NotificationDestination.grades);
      expect(of('grade_updated'), NotificationDestination.grades);
      expect(of('schedule_changed'), NotificationDestination.schedule);
      expect(of('schedule_exception'), NotificationDestination.schedule);
      expect(of('substitute_assigned'), NotificationDestination.schedule);
      expect(of('teacher_substituted'), NotificationDestination.schedule);
      expect(of('homeroom_assigned'), NotificationDestination.profile);
      expect(of('jenis_baru_dari_server'), isNull);
    });

    test('pesan Tanya Guru membawa id percakapan; tanpa id tidak ada tujuan', () {
      final open = NotificationRouter.resolve('question_message', const {'question_id': '7', 'student_id': '21'});
      expect(open?.destination, NotificationDestination.question);
      expect(open?.questionId, 7);
      expect(NotificationRouter.resolve('question_message', const {}), isNull);
    });

    test('student_id dibaca dari angka maupun teks (data push FCM selalu teks)', () {
      expect(NotificationRouter.resolve('grade_posted', {'student_id': 21})!.studentId, 21);
      expect(NotificationRouter.resolve('grade_posted', {'student_id': '21'})!.studentId, 21);
      expect(NotificationRouter.resolve('grade_posted', const {})!.studentId, isNull);
    });

    test('jenis tanpa tujuan tidak membuat permintaan', () {
      expect(NotificationRouter.open('jenis_baru_dari_server', const {}), isFalse);
      expect(NotificationRouter.pending.value, isNull);
    });
  });

  group('NotificationTabs', () {
    testWidgets('menutup layar di atasnya lalu pindah ke tab tujuan', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: _Shell()));
      await tester.tap(find.text('buka'));
      await tester.pumpAndSettle();
      expect(find.text('pusat notifikasi'), findsOneWidget);

      NotificationRouter.open('schedule_changed', const {'schedule_id': 4});
      await tester.pumpAndSettle();

      expect(find.text('pusat notifikasi'), findsNothing);
      expect(find.text('tab 1'), findsOneWidget);
      expect(NotificationRouter.pending.value, isNull);
    });

    testWidgets('pesan Tanya Guru membuka percakapannya tanpa pindah tab', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: _Shell()));
      await tester.tap(find.text('buka'));
      await tester.pumpAndSettle();

      NotificationRouter.open('question_message', const {'question_id': 7});
      await tester.pumpAndSettle();

      expect(find.text('pusat notifikasi'), findsNothing);
      expect(tester.state<_ShellState>(find.byType(_Shell)).question, 7);
    });

    testWidgets('permintaan sebelum kerangka tampil diambil saat tampil', (tester) async {
      NotificationRouter.open('schedule_exception', const {'student_id': '7'});

      await tester.pumpWidget(const MaterialApp(home: _Shell()));
      await tester.pump();

      expect(find.text('tab 1'), findsOneWidget);
      final state = tester.state<_ShellState>(find.byType(_Shell));
      expect(state.opened?.studentId, 7);
    });

    testWidgets('tujuan yang tidak ada di peran ini diabaikan', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: _Shell()));

      NotificationRouter.open('grade_posted', const {});
      await tester.pump();

      expect(find.text('tab 0'), findsOneWidget);
      expect(NotificationRouter.pending.value, isNull);
    });
  });
}
