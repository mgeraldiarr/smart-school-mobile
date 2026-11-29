import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../../../core/constants/api_constants.dart';
import '../../../core/network/api_service.dart';
import '../models/student_grade.dart';
import '../models/teacher_schedule.dart';

/// Nilai siswa untuk guru: pilih kelas+mapel (dari jadwal), lihat rekap per
/// siswa, lalu tambah/ubah/hapus nilai per asesmen lewat /teacher/grades.
class GradeProvider extends ChangeNotifier {
  final ApiService _api;

  GradeProvider({ApiService? api}) : _api = api ?? ApiService();

  List<TeachingAssignment> _assignments = const [];
  TeachingAssignment? _selected;
  List<StudentGradeSummary> _rows = const [];
  bool _isLoading = false;
  bool _isSaving = false;
  String? _errorMessage;

  List<TeachingAssignment> get assignments => _assignments;
  TeachingAssignment? get selected => _selected;
  List<StudentGradeSummary> get rows => _rows;
  bool get isLoading => _isLoading;
  bool get isSaving => _isSaving;
  String? get errorMessage => _errorMessage;

  StudentGradeSummary? rowOf(int studentId) {
    for (final r in _rows) {
      if (r.studentId == studentId) return r;
    }
    return null;
  }

  /// Muat kelas+mapel yang diajar, lalu rekap kelas terpilih (atau yang pertama).
  Future<void> load() async {
    await _guard(() async {
      final response = await _api.get(ApiConstants.teacherSchedules);
      final schedules = (response.data['data'] as List<dynamic>)
          .map((e) => TeacherSchedule.fromJson(e as Map<String, dynamic>));
      _assignments = TeachingAssignment.fromSchedules(schedules);
      _selected = _assignments.contains(_selected)
          ? _selected
          : (_assignments.isEmpty ? null : _assignments.first);
      await _loadRows();
    });
  }

  Future<void> select(TeachingAssignment assignment) async {
    _selected = assignment;
    _rows = const [];
    await _guard(_loadRows);
  }

  Future<void> refreshRows() => _guard(_loadRows);

  /// Tambah (id 0) atau ubah nilai. Data dimuat ulang setelah berhasil.
  Future<bool> save(GradeEntry entry) async {
    final target = _selected;
    if (target == null || _isSaving) return false;
    return _write(() => entry.id == 0
        ? _api.post(
            ApiConstants.teacherGrades,
            data: entry.toPayload(classId: target.classId, subjectId: target.subjectId),
          )
        : _api.put(ApiConstants.teacherGrade(entry.id), data: entry.toUpdatePayload()));
  }

  Future<bool> delete(GradeEntry entry) async {
    if (_isSaving) return false;
    return _write(() => _api.delete(ApiConstants.teacherGrade(entry.id)));
  }

  void clear() {
    _assignments = const [];
    _selected = null;
    _rows = const [];
    _errorMessage = null;
    notifyListeners();
  }

  Future<void> _loadRows() async {
    final target = _selected;
    if (target == null) {
      _rows = const [];
      return;
    }
    final results = await Future.wait([
      _api.get(ApiConstants.classStudents(target.classId)),
      _api.get(
        ApiConstants.teacherGrades,
        queryParameters: {'class_id': target.classId, 'subject_id': target.subjectId},
      ),
    ]);
    final students = [
      for (final s in results[0].data['data'] as List<dynamic>)
        (
          id: (s['id'] as num).toInt(),
          name: s['full_name']?.toString() ?? '-',
          nis: s['nis']?.toString() ?? '-',
        ),
    ];
    final grades = [
      for (final g in results[1].data['data'] as List<dynamic>)
        GradeEntry.fromJson(g as Map<String, dynamic>),
    ];
    _rows = StudentGradeSummary.forClass(students: students, grades: grades);
  }

  Future<void> _guard(Future<void> Function() task) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();
    try {
      await task();
    } on DioException catch (e) {
      _errorMessage = _messageOf(e) ?? 'Gagal memuat nilai. Periksa koneksi ke server.';
    } catch (_) {
      _errorMessage = 'Terjadi kesalahan saat memuat nilai.';
    }
    _isLoading = false;
    notifyListeners();
  }

  Future<bool> _write(Future<Response> Function() request) async {
    _isSaving = true;
    _errorMessage = null;
    notifyListeners();
    var ok = false;
    try {
      await request();
      ok = true;
      await _loadRows();
    } on DioException catch (e) {
      _errorMessage = _messageOf(e) ?? 'Gagal menyimpan nilai. Periksa koneksi ke server.';
    } catch (_) {
      _errorMessage = 'Terjadi kesalahan saat menyimpan nilai.';
    }
    _isSaving = false;
    notifyListeners();
    return ok;
  }

  static String? _messageOf(DioException e) {
    final body = e.response?.data;
    if (body is Map && body['message'] is String) return body['message'] as String;
    return null;
  }
}
