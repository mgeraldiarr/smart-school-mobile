import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';

import '../constants/api_constants.dart';
import '../network/api_service.dart';

/// Gagal mengunggah/menghapus foto; [message] siap ditampilkan ke pengguna.
class ProfilePhotoException implements Exception {
  final String message;
  const ProfilePhotoException(this.message);
}

/// Mengelola foto profil akun yang login: pilih dari kamera/galeri, unggah
/// ke server, dan hapus. Foto tersimpan di server (kontrak API §2), jadi ikut
/// tampil di HP lain dan setelah aplikasi dipasang ulang.
///
/// Dipakai bersama oleh profil guru dan wali murid. UI mendengarkan
/// perubahan lewat [ListenableBuilder]; [onChanged] memberi tahu pemilik data
/// akun (AuthProvider) agar `photo_url` yang tersimpan ikut berganti.
class ProfilePhotoController extends ChangeNotifier {
  /// Pembeda akun, supaya controller dibuat ulang saat akun berganti.
  final String ownerKey;
  final ApiService _api;
  final ImagePicker _picker;
  final ValueChanged<String?>? onChanged;

  ProfilePhotoController({
    required this.ownerKey,
    String? initialPhotoUrl,
    this.onChanged,
    ApiService? api,
    ImagePicker? picker,
  }) : _photoUrl = initialPhotoUrl,
       _api = api ?? ApiService(),
       _picker = picker ?? ImagePicker();

  String? _photoUrl;
  bool _isBusy = false;

  /// URL foto dari server. Null bila belum ada foto.
  String? get photoUrl => _photoUrl;
  bool get hasPhoto => _photoUrl != null;
  bool get isBusy => _isBusy;

  /// Membuka kamera/galeri lalu mengunggah. Mengembalikan false bila pengguna
  /// membatalkan. Error izin (PlatformException) diteruskan ke pemanggil;
  /// gagal unggah dilempar sebagai [ProfilePhotoException].
  Future<bool> pick(ImageSource source) async {
    if (_isBusy) return false;
    final picked = await _picker.pickImage(
      source: source,
      maxWidth: 720, // Cukup tajam untuk avatar, ukuran file tetap kecil.
      imageQuality: 85,
      preferredCameraDevice: CameraDevice.front,
    );
    if (picked == null) return false;
    await upload(picked);
    return true;
  }

  /// Mengunggah [file] sebagai foto profil baru.
  Future<void> upload(XFile file) => _run(() async {
    final name = file.name.isEmpty ? 'foto.jpg' : file.name;
    final form = FormData.fromMap({
      'photo': kIsWeb
          ? MultipartFile.fromBytes(await file.readAsBytes(), filename: name)
          : await MultipartFile.fromFile(file.path, filename: name),
    });
    final response = await _api.post(ApiConstants.profilePhoto, data: form);
    return (response.data['data'] as Map<String, dynamic>)['photo_url'] as String?;
  });

  Future<void> remove() => _run(() async {
    await _api.delete(ApiConstants.profilePhoto);
    return null;
  });

  Future<void> _run(Future<String?> Function() request) async {
    _setBusy(true);
    try {
      _photoUrl = await request();
      onChanged?.call(_photoUrl);
    } on DioException catch (e) {
      throw ProfilePhotoException(_messageOf(e));
    } finally {
      _setBusy(false);
    }
  }

  void _setBusy(bool value) {
    _isBusy = value;
    notifyListeners();
  }

  static String _messageOf(DioException e) {
    final body = e.response?.data;
    if (body is Map) {
      final errors = body['errors'];
      if (errors is Map && errors['photo'] is List && (errors['photo'] as List).isNotEmpty) {
        return (errors['photo'] as List).first.toString();
      }
      if (body['message'] is String) return body['message'] as String;
    }
    return 'Gagal menyimpan foto. Periksa koneksi ke server.';
  }
}
