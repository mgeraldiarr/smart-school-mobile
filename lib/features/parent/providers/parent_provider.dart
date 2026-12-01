import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';

import '../../../core/constants/api_constants.dart';
import '../../../core/network/api_service.dart';
import '../models/child_data.dart';

/// Semua data anak untuk wali murid (status hari ini, nilai, rekap presensi,
/// jadwal). Tiap bagian dimuat terpisah agar satu kegagalan tidak
/// mengosongkan layar lain.
class ParentProvider extends ChangeNotifier {
  final ApiService _api;

  ParentProvider({ApiService? api}) : _api = api ?? ApiService();

  ChildToday? today;
  ChildGrades? grades;
  AttendanceRecap? recap;
  ChildWeekSchedule? schedule;
  DateTime recapMonth = DateTime(DateTime.now().year, DateTime.now().month);

  final Set<String> _loading = {};
  final Map<String, String> _errors = {};

  bool isLoading(String part) => _loading.contains(part);
  String? errorOf(String part) => _errors[part];

  Future<void> loadToday() => _load('today', () async {
    final r = await _api.get(ApiConstants.studentStatus);
    today = ChildToday.fromJson(r.data['data'] as Map<String, dynamic>);
  });

  Future<void> loadGrades() => _load('grades', () async {
    final r = await _api.get(ApiConstants.studentGrades);
    grades = ChildGrades.fromJson(r.data['data'] as Map<String, dynamic>);
  });

  Future<void> loadRecap([DateTime? month]) {
    if (month != null) recapMonth = DateTime(month.year, month.month);
    return _load('recap', () async {
      final r = await _api.get(
        ApiConstants.attendanceRecap,
        queryParameters: {'month': DateFormat('yyyy-MM').format(recapMonth)},
      );
      recap = AttendanceRecap.fromJson(r.data['data'] as Map<String, dynamic>);
    });
  }

  Future<void> loadSchedule() => _load('schedule', () async {
    final r = await _api.get(ApiConstants.parentSchedules);
    schedule = ChildWeekSchedule.fromJson(r.data['data'] as Map<String, dynamic>);
  });

  /// Dipakai beranda: semua ringkasan sekaligus.
  Future<void> loadDashboard() async {
    await Future.wait([loadToday(), loadGrades(), loadRecap()]);
  }

  void clear() {
    today = null;
    grades = null;
    recap = null;
    schedule = null;
    _errors.clear();
    notifyListeners();
  }

  Future<void> _load(String part, Future<void> Function() task) async {
    _loading.add(part);
    _errors.remove(part);
    notifyListeners();
    try {
      await task();
    } on DioException catch (e) {
      final body = e.response?.data;
      _errors[part] = body is Map && body['message'] is String
          ? body['message'] as String
          : 'Gagal memuat data. Periksa koneksi ke server.';
    } catch (_) {
      _errors[part] = 'Terjadi kesalahan saat memuat data.';
    }
    _loading.remove(part);
    notifyListeners();
  }
}
