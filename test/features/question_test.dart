import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:smart_school_mobile/core/network/api_service.dart';
import 'package:smart_school_mobile/features/auth/providers/auth_provider.dart';
import 'package:smart_school_mobile/features/parent/providers/parent_provider.dart';
import 'package:smart_school_mobile/features/questions/models/question.dart';
import 'package:smart_school_mobile/features/questions/providers/question_provider.dart';
import 'package:smart_school_mobile/features/questions/screens/ask_teacher_screen.dart';
import 'package:smart_school_mobile/features/questions/screens/question_thread_screen.dart';

Map<String, dynamic> _question(
  int id, {
  String status = 'Menunggu',
  int unread = 0,
  String at = '2026-12-11T09:30:00+07:00',
  List<(String, String)>? messages,
}) => {
  'id': id,
  'topic': 'Nilai',
  'status': status,
  'student': {'id': 21, 'name': 'Ahmad Rizki', 'class': '8-A'},
  'teacher': {'id': 1, 'name': 'Siti Rahma, S.Pd.'},
  'parent': {'id': 4, 'name': 'Budi Pratama'},
  'last_message': messages?.last.$2 ?? 'Halo',
  'last_message_at': at,
  'unread_count': unread,
  if (messages != null)
    'messages': [
      for (final (i, m) in messages.indexed) {'id': i + 1, 'sender': m.$1, 'body': m.$2, 'created_at': at},
    ],
};

class _FakeApi extends ApiService {
  _FakeApi() : super.forTesting();

  final gets = <String, Map<String, dynamic>>{};
  final posts = <(String, dynamic)>[];
  Map<String, dynamic>? postReply;
  String? postError;
  Completer<void>? postGate;

  @override
  Future<Response> get(String path, {Map<String, dynamic>? queryParameters}) async {
    final id = queryParameters?['student_id'];
    return Response(
      requestOptions: RequestOptions(path: path),
      data: {'data': gets[id == null ? path : '$path?$id']},
    );
  }

  @override
  Future<Response> post(String path, {dynamic data, Map<String, dynamic>? queryParameters}) async {
    posts.add((path, data));
    await postGate?.future;
    final options = RequestOptions(path: path);
    if (postError != null) {
      throw DioException(
        requestOptions: options,
        response: Response(requestOptions: options, statusCode: 422, data: {'message': postError}),
      );
    }
    return Response(requestOptions: options, data: {'data': postReply});
  }
}

class _ParentAuth extends AuthProvider {
  @override
  String? get userRole => 'parent';

  @override
  Map<String, dynamic>? get userData => {
    'profile': {
      'id': 4,
      'full_name': 'Budi Pratama',
      'students': [
        {'id': 21, 'full_name': 'Ahmad Rizki', 'nis': '1', 'class_name': '8-A'},
        {'id': 22, 'full_name': 'Dewi Rizki', 'nis': '2', 'class_name': '7-B'},
      ],
    },
  };
}

void main() {
  late _FakeApi api;
  late QuestionProvider provider;

  setUpAll(() => initializeDateFormatting('id_ID'));

  setUp(() {
    api = _FakeApi();
    provider = QuestionProvider(api: api);
  });

  Future<void> pump(WidgetTester tester, Widget screen) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AuthProvider>(create: (_) => _ParentAuth()),
          ChangeNotifierProvider(create: (_) => ParentProvider(api: api)),
          ChangeNotifierProvider.value(value: provider),
        ],
        child: MaterialApp(home: screen),
      ),
    );
    await tester.pumpAndSettle();
  }

  group('QuestionProvider', () {
    test('menghitung yang belum dibaca dan yang menunggu balasan', () async {
      api.gets['/questions'] = {
        'items': [_question(1, unread: 2), _question(2, status: 'Dijawab'), _question(3, status: 'Selesai')],
      };
      await provider.refresh();

      expect(provider.unreadCount, 1);
      expect(provider.waitingCount, 1);
      expect(provider.items.first.otherName(teacher: true), 'Budi Pratama');
      expect(provider.items.first.otherName(teacher: false), 'Siti Rahma, S.Pd.');
    });

    test('membuka percakapan menghapus tanda belum dibaca di daftar', () async {
      api.gets['/questions'] = {
        'items': [_question(1, unread: 2)],
      };
      api.gets['/questions/1'] = _question(1, messages: [('parent', 'Halo')]);
      await provider.refresh();
      await provider.openThread(1, owner: Object());

      expect(provider.thread?.messages.single.body, 'Halo');
      expect(provider.unreadCount, 0);
    });

    test('layar lama yang tertutup belakangan tidak menutup layar baru', () async {
      api.gets['/questions/1'] = _question(1, messages: [('parent', 'Halo')]);
      final oldScreen = Object();
      final newScreen = Object();
      await provider.openThread(1, owner: oldScreen);
      await provider.openThread(1, owner: newScreen);

      provider.leaveThread(oldScreen);
      expect(provider.openId, 1);
      provider.leaveThread(newScreen);
      expect(provider.openId, isNull);
    });

    test('pesan baru dari server memperbarui percakapan yang terbuka', () async {
      api.gets['/questions'] = {'items': <dynamic>[]};
      api.gets['/questions/1'] = _question(1, messages: [('parent', 'Halo')]);
      await provider.openThread(1, owner: Object());

      api.gets['/questions/1'] = _question(1, status: 'Dijawab', messages: [('parent', 'Halo'), ('teacher', 'Ya')]);
      await provider.onNewMessage();

      expect(provider.thread?.messages, hasLength(2));
      expect(provider.thread?.status, QuestionStatus.answered);
    });

    test('pertanyaan baru di atas, yang selesai tetap di bawah', () async {
      api.gets['/questions'] = {
        'items': [_question(1), _question(2, status: 'Selesai')],
      };
      await provider.refresh();
      api.postReply = _question(3, at: '2026-12-11T10:00:00+07:00', messages: [('parent', 'Baru')]);

      await provider.ask(studentId: 21, teacherId: 1, topic: 'Nilai', message: '  Baru  ');

      expect(provider.items.map((q) => q.id), [3, 1, 2]);
      expect(api.posts.single.$2['message'], 'Baru');
    });

    test('ketukan ganda hanya mengirim sekali', () async {
      api.postGate = Completer();
      api.postReply = _question(1, messages: [('parent', 'Halo')]);
      final first = provider.reply(1, 'Halo');

      expect(await provider.reply(1, 'Halo'), isFalse);
      api.postGate!.complete();
      expect(await first, isTrue);
      expect(api.posts, hasLength(1));
    });

    test('keluar akun mengosongkan percakapan', () async {
      api.gets['/questions'] = {
        'items': [_question(1)],
      };
      await provider.refresh();
      provider.clear();

      expect(provider.items, isEmpty);
      expect(provider.hasLoaded, isFalse);
    });
  });

  test('jam untuk hari ini, tanggal untuk hari lain', () {
    final time = DateTime(2026, 12, 11, 9, 30);
    expect(questionTimeLabel(time, DateTime(2026, 12, 11, 20)), '09.30');
    expect(questionTimeLabel(time, DateTime(2026, 12, 12)), '11 Des');
  });

  testWidgets('balasan yang gagal terkirim tidak menghapus tulisan', (tester) async {
    api.gets['/questions/1'] = _question(1, messages: [('parent', 'Apakah ada remedial?')]);
    await pump(tester, const QuestionThreadScreen(questionId: 1));
    expect(find.text('Apakah ada remedial?'), findsOneWidget);
    expect(find.text('Menunggu balasan'), findsOneWidget);

    api.postError = 'Percakapan ini sudah selesai.';
    await tester.enterText(find.byType(TextField), 'Terima kasih');
    await tester.tap(find.byTooltip('Kirim'));
    await tester.pumpAndSettle();
    expect(find.text('Percakapan ini sudah selesai.'), findsOneWidget);
    expect(find.text('Terima kasih'), findsOneWidget);

    api.postError = null;
    api.postReply = _question(1, messages: [('parent', 'Apakah ada remedial?'), ('parent', 'Terima kasih')]);
    ScaffoldMessenger.of(tester.element(find.byType(TextField))).clearSnackBars();
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Kirim'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, isEmpty);
    expect(find.text('Terima kasih'), findsOneWidget);
  });

  testWidgets('menandai selesai meminta konfirmasi lalu menutup kolom balasan', (tester) async {
    api.gets['/questions/1'] = _question(1, messages: [('parent', 'Halo')]);
    await pump(tester, const QuestionThreadScreen(questionId: 1));

    api.postReply = _question(1, status: 'Selesai', messages: [('parent', 'Halo')]);
    await tester.tap(find.byTooltip('Tandai selesai'));
    await tester.pumpAndSettle();
    expect(api.posts, isEmpty);
    await tester.tap(find.widgetWithText(TextButton, 'Tandai selesai'));
    await tester.pumpAndSettle();

    expect(api.posts.single.$1, '/questions/1/close');
    expect(find.byType(TextField), findsNothing);
    expect(find.byTooltip('Tandai selesai'), findsNothing);
  });

  testWidgets('bertanya: ganti anak memuat gurunya, lalu membuka percakapan', (tester) async {
    Map<String, dynamic> options(String teacher, {bool homeroom = false}) => {
      'teachers': [
        {
          'id': 1,
          'name': teacher,
          'is_homeroom': homeroom,
          'subjects': ['IPA'],
        },
      ],
      'topics': ['Kehadiran', 'Nilai'],
    };
    api.gets['/parent/teachers?21'] = options('Siti Rahma, S.Pd.');
    api.gets['/parent/teachers?22'] = options('Andi Wijaya, S.Pd.', homeroom: true);
    await pump(tester, const AskTeacherScreen());
    expect(find.text('Siti Rahma, S.Pd.'), findsOneWidget);

    await tester.tap(find.textContaining('Dewi Rizki'));
    await tester.pumpAndSettle();
    expect(find.text('Siti Rahma, S.Pd.'), findsNothing);
    expect(find.text('Wali kelas • IPA'), findsOneWidget);

    FilledButton send() => tester.widget(find.widgetWithText(FilledButton, 'Kirim ke guru'));
    expect(send().onPressed, isNull);
    await tester.tap(find.text('Andi Wijaya, S.Pd.'));
    await tester.tap(find.text('Nilai'));
    await tester.enterText(find.byType(TextField), 'Apakah ada remedial?');
    await tester.pump();
    expect(send().onPressed, isNotNull);

    final created = _question(7, messages: [('parent', 'Apakah ada remedial?')]);
    api.postReply = created;
    api.gets['/questions/7'] = created;
    await tester.tap(find.text('Kirim ke guru'));
    await tester.pumpAndSettle();

    expect(api.posts.single.$2, {
      'student_id': 22,
      'teacher_id': 1,
      'topic': 'Nilai',
      'message': 'Apakah ada remedial?',
    });
    expect(find.byType(AskTeacherScreen), findsNothing);
    expect(find.byType(QuestionThreadScreen), findsOneWidget);
    expect(find.text('Apakah ada remedial?'), findsOneWidget);
  });
}
