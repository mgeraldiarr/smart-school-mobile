import 'package:dio/dio.dart';
import 'package:flutter/material.dart';

import '../../../core/constants/api_constants.dart';
import '../../../core/network/api_service.dart';
import '../models/teacher_profile_summary.dart';
import '../models/teacher_schedule.dart';

/// Hasil aksi guru (mulai mengajar / lapor berhalangan): pesan dari server.
class TeacherActionResult {
  final bool ok;
  final String message;

  const TeacherActionResult(this.ok, this.message);
}

class TeacherProvider extends ChangeNotifier {
  final ApiService _apiService;

  TeacherProvider({ApiService? api}) : _apiService = api ?? ApiService();

  bool _isLoading = false;
  String? _errorMessage;
  List<TeacherSchedule> _todaySchedules = const [];

  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  List<TeacherSchedule> get todaySchedules => _todaySchedules;

  /// Jam mengajar hari ini, tanpa pelajaran yang ditiadakan.
  double get teachingHours =>
      _todaySchedules.where((s) => !s.isCancelled).fold<int>(0, (sum, s) => sum + s.durationMinutes) / 60;

  // Jadwal yang belum selesai dan tidak ditiadakan, urut dari yang paling awal
  List<TeacherSchedule> remainingSchedules(DateTime now) => _todaySchedules
      .where((s) => !s.isCancelled && s.statusAt(now) != ScheduleStatus.finished)
      .toList();

  /// Pelajaran hari ini yang ditiadakan (libur/jam kosong).
  List<TeacherSchedule> get cancelledSchedules => _todaySchedules.where((s) => s.isCancelled).toList();

  // ==========================================
  // JADWAL MENGAJAR HARI INI
  // ==========================================
  /// Per tanggal (bukan nama hari) agar ikut memuat jadwal saat menjadi
  /// guru pengganti dan status kehadiran guru hari ini.
  Future<void> loadTodaySchedules({DateTime? now}) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final response = await _apiService.get(
        ApiConstants.teacherSchedules,
        queryParameters: {'date': _isoDate(now ?? DateTime.now())},
      );

      final data = response.data['data'] as List<dynamic>;
      _todaySchedules =
          data
              .map((e) => TeacherSchedule.fromJson(e as Map<String, dynamic>))
              .toList()
            ..sort((a, b) => a.startMinutes.compareTo(b.startMinutes));
    } on DioException catch (e) {
      final body = e.response?.data;
      _errorMessage = body is Map && body['message'] != null
          ? body['message'] as String
          : 'Gagal memuat jadwal. Periksa koneksi ke server.';
    } catch (_) {
      _errorMessage = 'Terjadi kesalahan saat memuat jadwal.';
    }

    _isLoading = false;
    notifyListeners();
  }

  // ==========================================
  // KEHADIRAN GURU
  // ==========================================
  /// POST /teacher/attendance/start. 409 (sudah dikonfirmasi) dianggap berhasil
  /// supaya guru tetap bisa lanjut ke presensi siswa.
  Future<TeacherActionResult> startTeaching(TeacherSchedule schedule) async {
    try {
      final response = await _apiService.post(
        ApiConstants.teacherAttendanceStart,
        data: {'schedule_id': schedule.id},
      );
      await loadTodaySchedules();
      return TeacherActionResult(true, _message(response.data) ?? 'Kehadiran Anda tercatat.');
    } on DioException catch (e) {
      final message = _message(e.response?.data);
      if (e.response?.statusCode == 409) {
        await loadTodaySchedules();
        return TeacherActionResult(true, message ?? 'Pelajaran ini sudah dikonfirmasi.');
      }
      return TeacherActionResult(false, message ?? 'Gagal mengonfirmasi. Periksa koneksi ke server.');
    } catch (_) {
      return const TeacherActionResult(false, 'Terjadi kesalahan saat mengonfirmasi.');
    }
  }

  /// POST /teacher/attendance/cancel-start. Hanya berhasil selama belum ada
  /// siswa yang tercatat presensinya pada sesi hari ini.
  Future<TeacherActionResult> cancelStartTeaching(int scheduleId, {DateTime? now}) async {
    try {
      final response = await _apiService.post(
        ApiConstants.teacherAttendanceCancelStart,
        data: {'schedule_id': scheduleId},
      );
      await loadTodaySchedules(now: now);
      return TeacherActionResult(
        true,
        _message(response.data) ?? 'Konfirmasi mulai mengajar dibatalkan.',
      );
    } on DioException catch (e) {
      return TeacherActionResult(
        false,
        _message(e.response?.data) ?? 'Gagal membatalkan mulai mengajar. Periksa koneksi ke server.',
      );
    } catch (_) {
      return const TeacherActionResult(false, 'Terjadi kesalahan saat membatalkan mulai mengajar.');
    }
  }

  /// POST /teacher/attendance/unavailable untuk jadwal hari ini.
  Future<TeacherActionResult> reportUnavailable(
    TeacherSchedule schedule, {
    required String reason,
    String? note,
    DateTime? now,
  }) async {
    try {
      final response = await _apiService.post(
        ApiConstants.teacherAttendanceUnavailable,
        data: {
          'schedule_id': schedule.id,
          'date': _isoDate(now ?? DateTime.now()),
          'reason': reason,
          'note': note,
        },
      );
      await loadTodaySchedules(now: now);
      return TeacherActionResult(true, _message(response.data) ?? 'Laporan terkirim.');
    } on DioException catch (e) {
      return TeacherActionResult(
        false,
        _message(e.response?.data) ?? 'Gagal mengirim laporan. Periksa koneksi ke server.',
      );
    } catch (_) {
      return const TeacherActionResult(false, 'Terjadi kesalahan saat mengirim laporan.');
    }
  }

  static String? _message(Object? body) =>
      body is Map && body['message'] is String ? body['message'] as String : null;

  static String _isoDate(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  // ==========================================
  // JADWAL MINGGUAN (TAB JADWAL)
  // ==========================================
  /// Hari sekolah, sama dengan enum `schedules.day_of_week` di backend.
  static const List<String> schoolDays = [
    'Senin',
    'Selasa',
    'Rabu',
    'Kamis',
    'Jumat',
    'Sabtu',
  ];

  Map<String, List<TeacherSchedule>> _weekSchedules = groupByDay(const []);
  bool _isLoadingWeek = false;
  String? _weekErrorMessage;

  Map<String, List<TeacherSchedule>> get weekSchedules => _weekSchedules;
  bool get isLoadingWeek => _isLoadingWeek;
  String? get weekErrorMessage => _weekErrorMessage;

  /// Semua jadwal guru, diatur admin di web, beserta libur/jam kosong pada
  /// minggu yang ditampilkan ([weekDates]).
  Future<void> loadWeekSchedules({DateTime? now}) async {
    _isLoadingWeek = true;
    _weekErrorMessage = null;
    notifyListeners();

    try {
      final response = await _apiService.get(
        ApiConstants.teacherSchedules,
        queryParameters: {'week': _isoDate(weekDates(now ?? DateTime.now()).first)},
      );
      final data = response.data['data'] as List<dynamic>;
      _weekSchedules = groupByDay(
        data.map((e) => TeacherSchedule.fromJson(e as Map<String, dynamic>)),
      );
    } on DioException catch (e) {
      final body = e.response?.data;
      _weekErrorMessage = body is Map && body['message'] != null
          ? body['message'] as String
          : 'Gagal memuat jadwal. Periksa koneksi ke server.';
    } catch (_) {
      _weekErrorMessage = 'Terjadi kesalahan saat memuat jadwal.';
    }

    _isLoadingWeek = false;
    notifyListeners();
  }

  /// Senin..Sabtu → jadwal hari itu, urut dari jam paling awal.
  static Map<String, List<TeacherSchedule>> groupByDay(
    Iterable<TeacherSchedule> schedules,
  ) {
    final week = {for (final day in schoolDays) day: <TeacherSchedule>[]};
    for (final s in schedules) {
      week[s.dayOfWeek]?.add(s); // Hari di luar Senin-Sabtu diabaikan.
    }
    for (final list in week.values) {
      list.sort((a, b) => a.startMinutes.compareTo(b.startMinutes));
    }
    return week;
  }

  /// Indeks [schoolDays] untuk tanggal ini; Minggu ditampilkan sebagai Senin.
  static int schoolDayIndex(DateTime date) =>
      date.weekday == DateTime.sunday ? 0 : date.weekday - 1;

  /// Tanggal Senin..Sabtu yang ditampilkan di tab Jadwal. Pada hari Minggu
  /// yang ditampilkan adalah minggu berikutnya.
  static List<DateTime> weekDates(DateTime now) {
    final toMonday = now.weekday == DateTime.sunday ? 1 : 1 - now.weekday;
    return List.generate(
      schoolDays.length,
      (i) => DateTime(now.year, now.month, now.day + toMonday + i),
    );
  }

  // ==========================================
  // RINGKASAN PROFIL (WALI KELAS, KELAS DIAMPU, JAM/MINGGU)
  // ==========================================
  TeacherProfileSummary _profileSummary = TeacherProfileSummary.empty;
  bool _isLoadingProfile = false;

  TeacherProfileSummary get profileSummary => _profileSummary;
  bool get isLoadingProfile => _isLoadingProfile;

  /// Gagal memuat = ringkasan lama tetap tampil (tidak mengganggu profil).
  Future<void> loadProfileSummary() async {
    _isLoadingProfile = true;
    notifyListeners();
    try {
      final response = await _apiService.get(ApiConstants.teacherProfile);
      _profileSummary = TeacherProfileSummary.fromJson(
        response.data['data'] as Map<String, dynamic>,
      );
    } catch (_) {
      // Dibiarkan: profil tetap tampil dengan data terakhir.
    }
    _isLoadingProfile = false;
    notifyListeners();
  }

  void clear() {
    _profileSummary = TeacherProfileSummary.empty;
    _weekSchedules = groupByDay(const []);
    _weekErrorMessage = null;
    _todaySchedules = const [];
    _errorMessage = null;
    notifyListeners();
  }
}
