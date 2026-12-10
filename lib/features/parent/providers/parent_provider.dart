import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';

import '../../../core/constants/api_constants.dart';
import '../../../core/network/api_service.dart';
import '../../teacher/providers/teacher_provider.dart' show TeacherProvider;
import '../models/child_data.dart';

/// Semua data anak untuk wali murid (status hari ini, nilai, rekap presensi,
/// jadwal). Tiap bagian dimuat terpisah agar satu kegagalan tidak
/// mengosongkan layar lain.
///
/// Wali dengan beberapa anak memilih anak lewat [selectChild]; semua request
/// lalu membawa `student_id`. [studentId] null = anak awal pilihan server.
class ParentProvider extends ChangeNotifier {
  final ApiService _api;

  ParentProvider({ApiService? api}) : _api = api ?? ApiService();

  ChildToday? today;
  ChildGrades? grades;
  AttendanceRecap? recap;
  ChildWeekSchedule? schedule;
  DateTime recapMonth = DateTime(DateTime.now().year, DateTime.now().month);

  int? _studentId;
  int? get studentId => _studentId;

  final Set<String> _loading = {};
  final Map<String, String> _errors = {};

  bool isLoading(String part) => _loading.contains(part);
  String? errorOf(String part) => _errors[part];

  Future<void> loadToday() => _load('today', () async {
    final child = _studentId;
    final r = await _api.get(ApiConstants.studentStatus, queryParameters: _child());
    if (child != _studentId) return; // Anak sudah diganti saat menunggu.
    today = ChildToday.fromJson(r.data['data'] as Map<String, dynamic>);
  });

  Future<void> loadGrades() => _load('grades', () async {
    final child = _studentId;
    final r = await _api.get(ApiConstants.studentGrades, queryParameters: _child());
    if (child != _studentId) return;
    grades = ChildGrades.fromJson(r.data['data'] as Map<String, dynamic>);
  });

  Future<void> loadRecap([DateTime? month]) {
    if (month != null) recapMonth = DateTime(month.year, month.month);
    return _load('recap', () async {
      final child = _studentId;
      final r = await _api.get(
        ApiConstants.attendanceRecap,
        queryParameters: {'month': DateFormat('yyyy-MM').format(recapMonth), ..._child()},
      );
      if (child != _studentId) return;
      recap = AttendanceRecap.fromJson(r.data['data'] as Map<String, dynamic>);
    });
  }

  /// Jadwal mingguan beserta libur/jam kosong pada minggu yang ditampilkan.
  Future<void> loadSchedule({DateTime? now}) => _load('schedule', () async {
    final child = _studentId;
    final monday = TeacherProvider.weekDates(now ?? DateTime.now()).first;
    final r = await _api.get(
      ApiConstants.parentSchedules,
      queryParameters: {..._child(), 'week': DateFormat('yyyy-MM-dd').format(monday)},
    );
    if (child != _studentId) return;
    schedule = ChildWeekSchedule.fromJson(r.data['data'] as Map<String, dynamic>);
  });

  /// Dipakai beranda: semua ringkasan sekaligus.
  Future<void> loadDashboard() async {
    await Future.wait([loadToday(), loadGrades(), loadRecap()]);
  }

  /// Ganti anak yang ditampilkan: data anak sebelumnya dibuang, lalu bagian
  /// yang sudah pernah dibuka dimuat ulang untuk anak ini.
  Future<void> selectChild(int id) async {
    if (id == _studentId) return;
    final hadSchedule = schedule != null;
    _studentId = id;
    today = null;
    grades = null;
    recap = null;
    schedule = null;
    _errors.clear();
    notifyListeners();
    await Future.wait([loadDashboard(), if (hadSchedule) loadSchedule()]);
  }

  Map<String, dynamic> _child() => {'student_id': ?_studentId};

  void clear() {
    _studentId = null;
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
