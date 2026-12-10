import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smart_school_mobile/core/constants/api_constants.dart';
import 'package:smart_school_mobile/core/network/api_service.dart';
import 'package:smart_school_mobile/core/services/push_service.dart';
import 'package:smart_school_mobile/features/auth/providers/auth_provider.dart';
import 'package:smart_school_mobile/features/auth/screens/force_change_password_screen.dart';
import 'package:smart_school_mobile/features/auth/screens/login_screen.dart';

class FakeApi extends ApiService {
  FakeApi() : super.forTesting();

  final posts = <(String, dynamic)>[];
  Map<String, dynamic>? changeError; // Isi respons 422 untuk ganti sandi.

  @override
  Future<Response> post(String path, {dynamic data, Map<String, dynamic>? queryParameters}) async {
    posts.add((path, data));
    final options = RequestOptions(path: path);
    if (path == ApiConstants.changePassword && changeError != null) {
      throw DioException(
        requestOptions: options,
        response: Response(requestOptions: options, statusCode: 422, data: changeError),
      );
    }
    return Response(requestOptions: options, statusCode: 200, data: {
      'data': path == ApiConstants.login
          ? {
              'token': '1|abc',
              'user': {'id': 1, 'role': 'parent', 'must_change_password': true},
            }
          : <String, dynamic>{},
    });
  }
}

class FakePush implements PushService {
  int registered = 0;

  @override
  Future<void> register() async => registered++;

  @override
  Future<void> unregister() async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late FakeApi api;
  late FakePush push;
  late AuthProvider auth;

  setUp(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    SharedPreferences.setMockInitialValues({});
    api = FakeApi();
    push = FakePush();
    auth = AuthProvider(api: api, push: push);
    await auth.login(identifier: '2026001', password: 'password123');
    api.posts.clear();
  });

  Future<void> pumpScreen(WidgetTester tester) => tester.pumpWidget(
    ChangeNotifierProvider.value(value: auth, child: const MaterialApp(home: ForceChangePasswordScreen())),
  );

  Future<void> fill(WidgetTester tester, String password, String confirm) async {
    await tester.enterText(find.byType(TextFormField).first, password);
    await tester.enterText(find.byType(TextFormField).last, confirm);
    await tester.tap(find.text('Simpan dan lanjutkan'));
    await tester.pumpAndSettle();
  }

  test('push baru didaftarkan setelah sandi awal diganti, dan status tersimpan di HP', () async {
    expect(auth.mustChangePassword, isTrue);
    expect(push.registered, 0);

    expect(await auth.setFirstPassword('sandiBaru123'), isTrue);

    expect(api.posts.single.$1, ApiConstants.changePassword);
    expect(api.posts.single.$2, {'password': 'sandiBaru123', 'password_confirmation': 'sandiBaru123'});
    expect(auth.mustChangePassword, isFalse);
    expect(push.registered, 1);
    expect((await api.getUserData())!['user']['must_change_password'], isFalse);
  });

  test('ditolak server: tetap wajib ganti sandi dan pesan server ditampilkan', () async {
    api.changeError = {
      'message': 'Data tidak valid.',
      'errors': {'password': ['Kata sandi awal dari sekolah tidak boleh dipakai lagi.']},
    };

    expect(await auth.setFirstPassword('password123'), isFalse);

    expect(auth.mustChangePassword, isTrue);
    expect(auth.errorMessage, 'Kata sandi awal dari sekolah tidak boleh dipakai lagi.');
    expect(push.registered, 0);
  });

  testWidgets('sandi pendek atau tidak sama tidak dikirim ke server', (tester) async {
    await pumpScreen(tester);

    await fill(tester, 'pendek', 'pendek');
    expect(find.text('Minimal 8 karakter.'), findsOneWidget);
    await fill(tester, 'sandiBaru123', 'sandiLain123');
    expect(find.text('Kata sandi tidak sama.'), findsOneWidget);

    expect(api.posts, isEmpty);
  });

  testWidgets('Keluar kembali ke halaman login', (tester) async {
    await pumpScreen(tester);

    await tester.ensureVisible(find.text('Keluar'));
    await tester.tap(find.text('Keluar'));
    await tester.pumpAndSettle();

    expect(auth.isAuthenticated, isFalse);
    expect(find.byType(LoginScreen), findsOneWidget);
  });
}
