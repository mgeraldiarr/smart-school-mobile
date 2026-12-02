import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:smart_school_mobile/core/constants/api_constants.dart';
import 'package:smart_school_mobile/core/network/api_service.dart';
import 'package:smart_school_mobile/core/services/profile_photo_controller.dart';

class FakeApi extends ApiService {
  FakeApi() : super.forTesting();

  final calls = <(String, String, dynamic)>[];
  DioException? error;

  @override
  Future<Response> post(String path, {dynamic data, Map<String, dynamic>? queryParameters}) async {
    calls.add(('POST', path, data));
    if (error != null) throw error!;
    return Response(requestOptions: RequestOptions(path: path), statusCode: 200, data: {
      'data': {'photo_url': 'https://x/api/profile-photos/abc.jpg'},
    });
  }

  @override
  Future<Response> delete(String path, {dynamic data}) async {
    calls.add(('DELETE', path, null));
    return Response(requestOptions: RequestOptions(path: path), statusCode: 200, data: {
      'data': {'photo_url': null},
    });
  }
}

void main() {
  late Directory dir;
  late XFile file;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('photo_test');
    final f = File('${dir.path}/me.jpg')..writeAsBytesSync([1, 2, 3]);
    file = XFile(f.path, name: 'me.jpg');
  });

  tearDown(() => dir.delete(recursive: true));

  test('unggah mengirim multipart field photo lalu memakai URL dari server', () async {
    final api = FakeApi();
    String? reported = 'belum';
    final controller = ProfilePhotoController(ownerKey: 't1', api: api, onChanged: (url) => reported = url);

    await controller.upload(file);

    final (method, path, data) = api.calls.single;
    expect(method, 'POST');
    expect(path, ApiConstants.profilePhoto);
    expect((data as FormData).files.single.key, 'photo');
    expect(controller.photoUrl, 'https://x/api/profile-photos/abc.jpg');
    expect(controller.hasPhoto, isTrue);
    expect(reported, controller.photoUrl);
    expect(controller.isBusy, isFalse);
  });

  test('hapus foto mengosongkan URL', () async {
    final api = FakeApi();
    String? reported = 'belum';
    final controller = ProfilePhotoController(
      ownerKey: 't1',
      initialPhotoUrl: 'https://x/old.jpg',
      api: api,
      onChanged: (url) => reported = url,
    );

    await controller.remove();

    expect(api.calls.single.$1, 'DELETE');
    expect(controller.hasPhoto, isFalse);
    expect(reported, isNull);
  });

  test('error validasi server diteruskan sebagai pesan, foto lama tetap', () async {
    final options = RequestOptions(path: ApiConstants.profilePhoto);
    final api = FakeApi()
      ..error = DioException(
        requestOptions: options,
        response: Response(requestOptions: options, statusCode: 422, data: {
          'message': 'The given data was invalid.',
          'errors': {
            'photo': ['Ukuran foto maksimal 2 MB.'],
          },
        }),
      );
    final controller = ProfilePhotoController(ownerKey: 't1', initialPhotoUrl: 'https://x/old.jpg', api: api);

    await expectLater(
      controller.upload(file),
      throwsA(isA<ProfilePhotoException>().having((e) => e.message, 'message', 'Ukuran foto maksimal 2 MB.')),
    );
    expect(controller.photoUrl, 'https://x/old.jpg');
    expect(controller.isBusy, isFalse);
  });
}
