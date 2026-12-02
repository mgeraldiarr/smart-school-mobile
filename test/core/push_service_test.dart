import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_school_mobile/core/constants/api_constants.dart';
import 'package:smart_school_mobile/core/network/api_service.dart';
import 'package:smart_school_mobile/core/services/push_service.dart';

class FakeApi extends ApiService {
  FakeApi() : super.forTesting();

  final calls = <(String, String, dynamic)>[];
  bool fail = false;

  Response _ok(String path) => Response(requestOptions: RequestOptions(path: path), statusCode: 200, data: {});

  @override
  Future<Response> post(String path, {dynamic data, Map<String, dynamic>? queryParameters}) async {
    calls.add(('POST', path, data));
    if (fail) throw DioException(requestOptions: RequestOptions(path: path));
    return _ok(path);
  }

  @override
  Future<Response> delete(String path, {dynamic data}) async {
    calls.add(('DELETE', path, data));
    return _ok(path);
  }
}

void main() {
  test('tanpa Firebase: register tidak melakukan apa-apa', () async {
    final api = FakeApi();
    final push = PushService.forTesting(api);

    await push.register();

    expect(push.isAvailable, isFalse);
    expect(api.calls, isEmpty);
  });

  test('token dikirim ke server, lalu dihapus saat logout', () async {
    final api = FakeApi();
    final push = PushService.forTesting(api);

    await push.sendToken('hp-1');
    await push.unregister();

    // Record berisi Map tidak bisa dibandingkan langsung, jadi dicek per bagian.
    expect(api.calls.map((c) => '${c.$1} ${c.$2}'), ['POST ${ApiConstants.deviceToken}', 'DELETE ${ApiConstants.deviceToken}']);
    expect(api.calls[0].$3, {'token': 'hp-1', 'platform': 'android'});
    expect(api.calls[1].$3, {'token': 'hp-1'});
  });

  test('gagal kirim token tidak melempar error dan logout tanpa token tidak memanggil server', () async {
    final api = FakeApi()..fail = true;
    final push = PushService.forTesting(api);

    await push.sendToken('hp-1'); // tidak melempar
    api.calls.clear();
    await push.unregister();
    await push.unregister(); // token sudah dikosongkan

    expect(api.calls.where((c) => c.$1 == 'DELETE'), hasLength(1));
  });
}
