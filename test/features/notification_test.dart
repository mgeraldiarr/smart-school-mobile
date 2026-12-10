import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_school_mobile/core/network/api_service.dart';
import 'package:smart_school_mobile/features/notifications/models/app_notification.dart';
import 'package:smart_school_mobile/features/notifications/providers/notification_provider.dart';

Map<String, dynamic> item(int id, {String? readAt, String createdAt = '2026-11-23T07:31:00+07:00'}) => {
  'id': id,
  'type': 'student_attendance',
  'title': 'Kehadiran Siswa',
  'body': 'Ahmad hadir pada Matematika pukul 07:31 WIB.',
  'data': {'student_id': 21},
  'read_at': readAt,
  'created_at': createdAt,
};

class FakeApi extends ApiService {
  FakeApi() : super.forTesting();

  final gets = <Map<String, dynamic>?>[];
  final posts = <String>[];
  final deletes = <String>[];
  bool failPost = false;
  int? failDelete; // Kode HTTP saat DELETE gagal; null = berhasil.

  @override
  Future<Response> get(String path, {Map<String, dynamic>? queryParameters}) async {
    expect(path, '/notifications');
    gets.add(queryParameters);
    final page = queryParameters?['page'] as int? ?? 1;
    final items = page == 1 ? [item(3), item(2, readAt: '2026-11-23T08:00:00+07:00')] : [item(1)];
    return _ok({
      'items': items,
      'meta': {'current_page': page, 'last_page': 2, 'total': 3, 'unread_count': 2},
    });
  }

  @override
  Future<Response> post(String path, {dynamic data, Map<String, dynamic>? queryParameters}) async {
    posts.add(path);
    if (failPost) {
      throw DioException(requestOptions: RequestOptions(path: path));
    }
    return _ok({'unread_count': path.endsWith('read-all') ? 0 : 1});
  }

  @override
  Future<Response> delete(String path, {dynamic data}) async {
    deletes.add(path);
    final code = failDelete;
    if (code != null) {
      throw DioException(
        requestOptions: RequestOptions(path: path),
        response: Response(requestOptions: RequestOptions(path: path), statusCode: code),
      );
    }
    return _ok({'unread_count': 1});
  }

  Response _ok(Map<String, dynamic> data) =>
      Response(requestOptions: RequestOptions(), statusCode: 200, data: {'status': 'success', 'data': data});
}

void main() {
  group('AppNotification', () {
    test('dibaca dari kontrak API', () {
      final n = AppNotification.fromJson(item(3));

      expect(n.id, 3);
      expect(n.kind, NotificationKind.attendance);
      expect(n.isUnread, isTrue);
      expect(n.createdAt, DateTime.utc(2026, 11, 23, 0, 31));
    });

    test('jenis yang belum dikenal tetap tampil sebagai info umum', () {
      expect(NotificationKind.fromType('jenis_baru_dari_server'), NotificationKind.info);
      expect(NotificationKind.fromType('teacher_substituted'), NotificationKind.substitute);
      expect(NotificationKind.fromType('student_absent'), NotificationKind.absent);
      expect(NotificationKind.fromType('grade_updated'), NotificationKind.grade);
    });

    test('dikelompokkan Hari ini, Kemarin, lalu tanggal', () {
      final now = DateTime(2026, 11, 23, 9);

      expect(notificationGroupLabel(DateTime(2026, 11, 23, 7), now), 'HARI INI');
      expect(notificationGroupLabel(DateTime(2026, 11, 22, 23), now), 'KEMARIN');
      expect(notificationGroupLabel(DateTime(2026, 11, 20, 7), now), '20 NOVEMBER 2026');
    });
  });

  group('NotificationProvider', () {
    test('refresh memuat halaman pertama dan jumlah belum dibaca', () async {
      final p = NotificationProvider(api: FakeApi());
      await p.refresh();

      expect(p.items.map((n) => n.id), [3, 2]);
      expect(p.unreadCount, 2);
      expect(p.hasMore, isTrue);
    });

    test('loadMore menambah halaman berikutnya lalu berhenti di halaman terakhir', () async {
      final api = FakeApi();
      final p = NotificationProvider(api: api);
      await p.refresh();
      await p.loadMore();
      await p.loadMore();

      expect(p.items.map((n) => n.id), [3, 2, 1]);
      expect(p.hasMore, isFalse);
      expect(api.gets.length, 2);
    });

    test('tandai satu dibaca memakai jumlah dari server', () async {
      final api = FakeApi();
      final p = NotificationProvider(api: api);
      await p.refresh();

      await p.markRead(p.items.first);

      expect(api.posts, ['/notifications/3/read']);
      expect(p.items.first.isUnread, isFalse);
      expect(p.unreadCount, 1);
    });

    test('notifikasi yang sudah dibaca tidak dikirim ulang', () async {
      final api = FakeApi();
      final p = NotificationProvider(api: api);
      await p.refresh();

      await p.markRead(p.items.last);

      expect(api.posts, isEmpty);
    });

    test('tandai semua dibaca; bila gagal, tampilan dikembalikan', () async {
      final api = FakeApi();
      final p = NotificationProvider(api: api);
      await p.refresh();

      api.failPost = true;
      await p.markAllRead();
      expect(p.unreadCount, 2);
      expect(p.items.first.isUnread, isTrue);
      expect(p.errorMessage, isNotNull);

      api.failPost = false;
      await p.markAllRead();
      expect(p.unreadCount, 0);
      expect(p.items.every((n) => !n.isUnread), isTrue);
    });

    test('hapus satu: langsung hilang dari daftar dan jumlah belum dibaca berkurang', () async {
      final api = FakeApi();
      final p = NotificationProvider(api: api);
      await p.refresh();

      final ok = await p.remove(p.items.first);

      expect(ok, isTrue);
      expect(api.deletes, ['/notifications/3']);
      expect(p.items.map((n) => n.id), [2]);
      expect(p.unreadCount, 1);
    });

    test('hapus satu gagal: item dikembalikan ke posisinya', () async {
      final api = FakeApi()..failDelete = 500;
      final p = NotificationProvider(api: api);
      await p.refresh();

      final ok = await p.remove(p.items.first);

      expect(ok, isFalse);
      expect(p.items.map((n) => n.id), [3, 2]);
      expect(p.unreadCount, 2);
      expect(p.errorMessage, isNotNull);
    });

    test('hapus satu yang sudah tidak ada di server (404) dianggap berhasil', () async {
      final api = FakeApi()..failDelete = 404;
      final p = NotificationProvider(api: api);
      await p.refresh();

      expect(await p.remove(p.items.first), isTrue);
      expect(p.items.map((n) => n.id), [2]);
    });

    test('hapus yang sudah dibaca lalu muat ulang dari server', () async {
      final api = FakeApi();
      final p = NotificationProvider(api: api);
      await p.refresh();
      expect(p.hasRead, isTrue);

      expect(await p.removeRead(), isTrue);

      expect(api.deletes, ['/notifications']);
      expect(api.gets.length, 2); // refresh awal + muat ulang setelah hapus
    });

    test('tandai dibaca dari push memakai id', () async {
      final api = FakeApi();
      final p = NotificationProvider(api: api);
      await p.refresh();

      await p.markReadById(3);
      await p.markReadById(99); // Tidak ada di daftar: diabaikan.

      expect(api.posts, ['/notifications/3/read']);
    });
  });
}
