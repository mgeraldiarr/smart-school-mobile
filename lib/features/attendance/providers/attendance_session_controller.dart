import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../../../core/constants/api_constants.dart';
import '../../../core/network/api_service.dart';
import '../models/attendance_session.dart';

/// Presensi satu jadwal hari ini: memuat sesi dari server dan menyimpan
/// koreksi manual guru (POST /teacher/attendance/manual) per siswa.
class AttendanceSessionController extends ChangeNotifier {
  final int scheduleId;

  /// "YYYY-MM-DD" untuk pertemuan lampau (riwayat, hanya dilihat); null = hari ini.
  final String? date;
  final ApiService _api;

  AttendanceSessionController({required this.scheduleId, this.date, ApiService? api})
    : _api = api ?? ApiService();

  AttendanceSession? _session;
  final Map<int, AttendanceStatus> _pending = {};
  bool _isLoading = false;
  bool _isSaving = false;
  String? _errorMessage;

  AttendanceSession? get session => _session;
  bool get isLoading => _isLoading;
  bool get isSaving => _isSaving;
  String? get errorMessage => _errorMessage;
  int get pendingCount => _pending.length;
  bool isPending(int studentId) => _pending.containsKey(studentId);

  /// Status yang ditampilkan: perubahan yang belum disimpan, atau dari server.
  AttendanceStatus statusOf(int studentId) =>
      _pending[studentId] ?? _serverStatus(studentId) ?? AttendanceStatus.belumAbsen;

  Future<void> load() async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();
    try {
      final response = await _api.get(
        ApiConstants.sessionAttendance,
        queryParameters: {'schedule_id': scheduleId, 'date': ?date},
      );
      _session = AttendanceSession.fromJson(response.data['data'] as Map<String, dynamic>);
    } on DioException catch (e) {
      _errorMessage = _messageOf(e) ?? 'Gagal memuat presensi. Periksa koneksi ke server.';
    } catch (_) {
      _errorMessage = 'Terjadi kesalahan saat memuat presensi.';
    }
    _isLoading = false;
    notifyListeners();
  }

  void setStatus(int studentId, AttendanceStatus status) {
    if (status == _serverStatus(studentId)) {
      _pending.remove(studentId);
    } else {
      _pending[studentId] = status;
    }
    notifyListeners();
  }

  /// Kirim semua perubahan. Mengembalikan jumlah yang berhasil; yang gagal
  /// tetap tertunda dan pesan errornya disimpan di [errorMessage].
  Future<int> savePending() async {
    if (_isSaving || _pending.isEmpty) return 0;
    _isSaving = true;
    _errorMessage = null;
    notifyListeners();

    var saved = 0;
    for (final entry in Map.of(_pending).entries) {
      try {
        await _api.post(
          ApiConstants.manualAttendance,
          data: {'student_id': entry.key, 'schedule_id': scheduleId, 'status': entry.value.apiValue},
        );
        _pending.remove(entry.key);
        saved++;
      } on DioException catch (e) {
        _errorMessage = _messageOf(e) ?? 'Sebagian presensi gagal disimpan. Coba lagi.';
      } catch (_) {
        _errorMessage = 'Sebagian presensi gagal disimpan. Coba lagi.';
      }
    }

    _isSaving = false;
    if (saved > 0) {
      final error = _errorMessage;
      await load(); // Ambil status & jam masuk terbaru dari server.
      _errorMessage ??= error;
    }
    notifyListeners();
    return saved;
  }

  AttendanceStatus? _serverStatus(int studentId) {
    for (final s in _session?.students ?? const <StudentAttendance>[]) {
      if (s.studentId == studentId) return s.status;
    }
    return null;
  }

  static String? _messageOf(DioException e) {
    final body = e.response?.data;
    if (body is Map && body['message'] is String) return body['message'] as String;
    return null;
  }
}
