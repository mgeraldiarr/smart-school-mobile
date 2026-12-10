import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';

import '../../../core/constants/api_constants.dart';
import '../../../core/network/api_service.dart';
import '../../../core/services/push_service.dart';

class AuthProvider extends ChangeNotifier {
  final ApiService _apiService;
  final PushService _push;

  AuthProvider({PushService? push, ApiService? api})
    : _push = push ?? PushService.instance,
      _apiService = api ?? ApiService();

  /// Push hanya untuk guru & wali (admin tidak menerima notifikasi), dan baru
  /// setelah sandi awal diganti.
  void _registerPush(String? role) {
    if (mustChangePassword) return;
    if (role == 'teacher' || role == 'parent') unawaited(_push.register());
  }

  bool _isLoading = false;
  String? _errorMessage;
  Map<String, dynamic>? _userData;
  String? _userRole;

  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  Map<String, dynamic>? get userData => _userData;
  String? get userRole => _userRole;
  bool get isAuthenticated => _userData != null;

  /// Akun masih memakai sandi awal dari sekolah (`user.must_change_password`).
  bool get mustChangePassword => (_userData?['user'] as Map?)?['must_change_password'] == true;

  // Respons login menyimpan profil di 'teacher', sedangkan /auth/me di 'profile'.
  // 'profile' didahulukan karena selalu berasal dari data server terbaru.
  Map<String, dynamic>? get teacherProfile =>
      (_userData?['profile'] ?? _userData?['teacher']) as Map<String, dynamic>?;

  void _setLoading(bool value) {
    _isLoading = value;
    notifyListeners();
  }

  void clearError() {
    _errorMessage = null;
    notifyListeners();
  }

  // ==========================================
  // 1. LOGIN TERPADU (NUPTK / NIS / USERNAME ADMIN)
  // ==========================================
  // Server yang menentukan peran dari identifier; aplikasi tidak menebak
  // dari panjang angka. Peran dibaca dari data.user.role.
  Future<bool> login({
    required String identifier,
    required String password,
  }) async {
    _setLoading(true);
    _errorMessage = null;

    try {
      final response = await _apiService.post(
        ApiConstants.login,
        data: {'identifier': identifier.trim(), 'password': password},
      );

      final data = response.data['data'] as Map<String, dynamic>;
      final role = (data['user'] as Map<String, dynamic>?)?['role'] as String?;
      if (role == null) {
        _errorMessage = 'Respons server tidak dikenali. Silakan coba lagi.';
        _setLoading(false);
        return false;
      }

      await _apiService.saveSession(token: data['token'] as String, role: role);
      await _apiService.saveUserData(data);
      _userData = data;
      _userRole = role;
      _registerPush(role);

      _setLoading(false);
      return true;
    } on DioException catch (e) {
      final body = e.response?.data;
      _errorMessage = body is Map && body['message'] is String
          ? body['message'] as String
          : e.response == null
              ? 'Tidak bisa terhubung ke server. Periksa koneksi internet.'
              : 'NUPTK/NIS atau kata sandi salah.';
    } catch (e) {
      _errorMessage = 'Terjadi kesalahan sistem. Silakan coba lagi.';
    }

    _setLoading(false);
    return false;
  }

  // ==========================================
  // 3. CEK SESI LOGIN (AUTO LOGIN SAAT BUKA APLIKASI)
  // ==========================================
  // Sesi hanya berakhir bila pengguna menekan Keluar atau server menolak token
  // (401). Gangguan jaringan tidak memaksa pengguna login ulang.
  Future<bool> tryAutoLogin() async {
    final token = await _apiService.getToken();
    final role = await _apiService.getUserRole();

    if (token == null || role == null) {
      return false;
    }

    try {
      final response = await _apiService
          .get(ApiConstants.me)
          .timeout(_autoLoginTimeout);
      final data = response.data['data'] as Map<String, dynamic>;
      // /auth/me tidak mengirim profil siswa/guru selengkap respons login,
      // jadi data lama digabung dengan data terbaru dari server.
      final cached = await _apiService.getUserData() ?? {};
      _userData = {...cached, ...data};
      await _apiService.saveUserData(_userData!);
    } on DioException catch (e) {
      if (e.response?.statusCode == 401) {
        await _apiService.clearSession(); // Token dicabut atau kedaluwarsa.
        return false;
      }
      if (!await _restoreCachedUser()) return false;
    } on TimeoutException {
      if (!await _restoreCachedUser()) return false;
    } catch (_) {
      // Respons tak terduga (misal halaman error ngrok): tetap pakai cache.
      if (!await _restoreCachedUser()) return false;
    }

    _userRole = role;
    _registerPush(role);
    notifyListeners();
    return true;
  }

  static const _autoLoginTimeout = Duration(seconds: 8);

  /// URL foto profil akun ini (`user.photo_url`), null bila belum ada.
  String? get photoUrl => (_userData?['user'] as Map?)?['photo_url'] as String?;

  /// Dipanggil setelah foto profil diunggah/dihapus agar data akun tersimpan ikut berganti.
  Future<void> updatePhotoUrl(String? url) => _updateUser({'photo_url': url});

  Future<void> _updateUser(Map<String, dynamic> changes) async {
    final data = _userData;
    if (data == null) return;
    _userData = {
      ...data,
      'user': {...?(data['user'] as Map<String, dynamic>?), ...changes},
    };
    await _apiService.saveUserData(_userData!);
    notifyListeners();
  }

  /// Mengganti sandi awal dari sekolah (layar wajib ganti sandi). Sandi lama
  /// tidak dikirim: server mengizinkannya selama akun wajib ganti sandi.
  Future<bool> setFirstPassword(String password) async {
    _errorMessage = null;
    _setLoading(true);
    try {
      await _apiService.post(
        ApiConstants.changePassword,
        data: {'password': password, 'password_confirmation': password},
      );
      await _updateUser({'must_change_password': false});
      _registerPush(_userRole);
      _setLoading(false);
      return true;
    } on DioException catch (e) {
      final body = e.response?.data;
      final errors = body is Map ? body['errors'] : null;
      _errorMessage = errors is Map && errors.isNotEmpty
          ? (errors.values.first as List).first.toString()
          : body is Map && body['message'] is String
              ? body['message'] as String
              : 'Gagal menyimpan kata sandi. Periksa koneksi ke server.';
    } catch (_) {
      _errorMessage = 'Terjadi kesalahan sistem. Silakan coba lagi.';
    }
    _setLoading(false);
    return false;
  }

  /// Pakai data akun tersimpan saat server tidak bisa dihubungi.
  Future<bool> _restoreCachedUser() async {
    final cached = await _apiService.getUserData();
    if (cached == null) return false;
    _userData = cached;
    return true;
  }

  // ==========================================
  // 4. LUPA KATA SANDI (GMAIL OTP)
  // ==========================================
  Future<bool> requestOtp(String email) async {
    _setLoading(true);
    _errorMessage = null;

    try {
      final response = await _apiService.post(
        ApiConstants.forgotPassword,
        data: {'email': email.trim()},
      );
      _setLoading(false);
      return response.statusCode == 200;
    } on DioException catch (e) {
      _errorMessage = e.response?.data['message'] ?? 'Email tidak ditemukan.';
    } catch (_) {
      _errorMessage = 'Gagal mengirim kode OTP.';
    }

    _setLoading(false);
    return false;
  }

  Future<bool> verifyOtp(String email, String otp) async {
    _setLoading(true);
    _errorMessage = null;

    try {
      final response = await _apiService.post(
        ApiConstants.verifyOtp,
        data: {'email': email.trim(), 'otp': otp.trim()},
      );
      _setLoading(false);
      return response.statusCode == 200;
    } on DioException catch (e) {
      _errorMessage = e.response?.data['message'] ?? 'Kode OTP tidak sesuai.';
    } catch (_) {
      _errorMessage = 'Gagal memverifikasi OTP.';
    }

    _setLoading(false);
    return false;
  }

  Future<bool> resetPassword({
    required String email,
    required String otp,
    required String newPassword,
  }) async {
    _setLoading(true);
    _errorMessage = null;

    try {
      final response = await _apiService.post(
        ApiConstants.resetPassword,
        data: {
          'email': email.trim(),
          'otp': otp.trim(),
          'password': newPassword,
          'password_confirmation': newPassword,
        },
      );
      _setLoading(false);
      return response.statusCode == 200;
    } on DioException catch (e) {
      _errorMessage =
          e.response?.data['message'] ?? 'Gagal memperbarui kata sandi.';
    } catch (_) {
      _errorMessage = 'Terjadi kesalahan sistem.';
    }

    _setLoading(false);
    return false;
  }

  // ==========================================
  // 5. KELUAR SESI (LOGOUT)
  // ==========================================
  Future<void> logout() async {
    // Hapus token push selagi token login masih berlaku.
    await _push.unregister();
    try {
      await _apiService.post(ApiConstants.logout);
    } catch (_) {}

    await _apiService.clearSession();
    _userData = null;
    _userRole = null;
    _errorMessage = null;
    notifyListeners();
  }
}
