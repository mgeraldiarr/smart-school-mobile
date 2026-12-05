import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_school_mobile/core/network/api_service.dart';
import 'package:smart_school_mobile/features/notifications/providers/notification_provider.dart';

Map<String, dynamic> item(int id, {String type = 'student_attendance'}) => {
  'id': id,
  'type': type,
  'title': 'Notif $id',
  'body': 'Isi $id',
  'data': <String, dynamic>{},
  'read_at': null,
  'created_at': '2026-11-23T07:31:00+07:00',
};

/// Server palsu: halaman 1 berisi [page1], bisa diganti untuk mensimulasikan notifikasi baru.
class FakeApi extends ApiService {
  FakeApi() : super.forTesting();

  List<Map<String, dynamic>> page1 = [item(2), item(1)];
  int gets = 0;
  bool fail = false;

  @override
  Future<Response> get(String path, {Map<String, dynamic>? queryParameters}) async {
    gets++;
    if (fail) throw DioException(requestOptions: RequestOptions(path: path));
    return Response(requestOptions: RequestOptions(path: path), statusCode: 200, data: {
      'data': {
        'items': page1,
        'meta': {'current_page': 1, 'last_page': 1, 'total': page1.length, 'unread_count': page1.length},
      },
    });
  }
}

void main() {
  test('sync pertama hanya patokan: tidak ada yang dianggap baru', () async {
    final provider = NotificationProvider(api: FakeApi());

    expect(await provider.sync(), isEmpty);
    expect(provider.items.map((n) => n.id), [2, 1]);
    expect(provider.unreadCount, 2);
  });

  test('notifikasi baru disisipkan di atas dan dikembalikan', () async {
    final api = FakeApi();
    final provider = NotificationProvider(api: api);
    await provider.refresh();

    api.page1 = [item(4, type: 'student_absent'), item(3), item(2), item(1)];
    final fresh = await provider.sync();

    expect(fresh.map((n) => n.id), [4, 3]);
    expect(fresh.first.type, 'student_absent');
    expect(provider.items.map((n) => n.id), [4, 3, 2, 1]);
    expect(provider.unreadCount, 4);
  });

  test('tanpa perubahan atau saat server gagal: tidak ada yang baru, daftar tetap', () async {
    final api = FakeApi();
    final provider = NotificationProvider(api: api);
    await provider.refresh();

    expect(await provider.sync(), isEmpty);
    api.fail = true;
    expect(await provider.sync(), isEmpty);
    expect(provider.items.map((n) => n.id), [2, 1]);
    expect(provider.errorMessage, isNull); // Sync diam-diam tidak memunculkan error di layar.
  });

  test('setelah logout (clear), sync berikutnya menjadi patokan baru', () async {
    final api = FakeApi();
    final provider = NotificationProvider(api: api);
    await provider.refresh();
    provider.clear();

    api.page1 = [item(9)];
    expect(await provider.sync(), isEmpty);
    expect(provider.items.map((n) => n.id), [9]);
  });
}
