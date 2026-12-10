import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../../../core/constants/api_constants.dart';
import '../../../core/network/api_service.dart';
import '../../face_recognition/face_embedder.dart';
import '../models/admin_class_summary.dart';
import '../models/admin_student.dart';
import '../models/face_duplicate.dart';

/// Data untuk admin di aplikasi: progres per kelas, daftar siswa, serta
/// simpan/hapus data wajah. Embedding sudah dihitung di HP sebelum dikirim.
class AdminProvider extends ChangeNotifier {
  /// Harus sama dengan `config/face.php` di backend.
  static const modelVersion = FaceEmbedder.modelVersion;

  final ApiService _api;

  AdminProvider({ApiService? api}) : _api = api ?? ApiService();

  List<AdminClassSummary> _classes = const [];
  List<AdminStudent> _students = const [];
  int? _studentsClassId;
  bool _isLoading = false;
  bool _isSaving = false;
  String? _errorMessage;
  List<FaceDuplicate> _duplicates = const [];

  List<AdminClassSummary> get classes => _classes;
  List<AdminStudent> get students => _students;
  bool get isLoading => _isLoading;
  bool get isSaving => _isSaving;
  String? get errorMessage => _errorMessage;

  /// Siswa yang wajahnya mirip pada [enroll] terakhir. Terisi berarti data
  /// belum disimpan dan menunggu keputusan admin.
  List<FaceDuplicate> get duplicates => _duplicates;

  Future<void> loadClasses() async {
    await _load(() async {
      final response = await _api.get(ApiConstants.adminClasses);
      _classes = _list(response)
          .map((e) => AdminClassSummary.fromJson(e as Map<String, dynamic>))
          .toList();
    }, fallback: 'Gagal memuat daftar kelas.');
  }

  /// Daftar siswa selalu milik satu kelas. Saat pindah kelas atau saat
  /// memuat gagal, daftar lama dibuang supaya admin tidak melihat siswa kelas
  /// lain di bawah judul kelas ini (dan salah mendaftarkan wajah).
  Future<void> loadStudents(int classId, {String search = ''}) async {
    if (_studentsClassId != classId) {
      _students = const [];
      _studentsClassId = classId;
    }
    await _load(onError: () => _students = const [], () async {
      final response = await _api.get(
        ApiConstants.adminClassStudents(classId),
        queryParameters: search.trim().isEmpty ? null : {'search': search.trim()},
      );
      _students = _list(response)
          .map((e) => AdminStudent.fromJson(e as Map<String, dynamic>))
          .toList();
    }, fallback: 'Gagal memuat daftar siswa.');
  }

  /// Siswa berikutnya yang belum punya data wajah setelah [studentId], berputar
  /// ke awal daftar. Null bila semua sudah terdaftar.
  AdminStudent? nextUnenrolled(int studentId) {
    final current = _students.indexWhere((s) => s.id == studentId);
    final ordered = [..._students.skip(current + 1), ..._students.take(current + 1)];
    for (final student in ordered) {
      if (!student.faceEnrolled && student.id != studentId) return student;
    }
    return null;
  }

  /// Simpan (atau timpa) data wajah. Panggilan kedua saat masih mengirim
  /// langsung ditolak, supaya tombol Simpan yang ditekan dua kali tidak
  /// menghasilkan dua request. [allowDuplicate] hanya setelah admin memastikan
  /// siswa yang mirip ([duplicates]) memang orang berbeda.
  Future<bool> enroll(int studentId, List<List<double>> embeddings, {bool allowDuplicate = false}) async {
    if (_isSaving) return false;
    return _save(
      () => _api.post(
        ApiConstants.adminFaceEnrollment(studentId),
        data: {
          'model_version': modelVersion,
          'embeddings': embeddings,
          // Alur pendaftaran mewajibkan siswa menoleh ke dua sisi.
          'liveness_passed': true,
          if (allowDuplicate) 'allow_duplicate': true,
        },
      ),
      fallback: 'Gagal menyimpan data wajah.',
    );
  }

  Future<bool> deleteEnrollment(int studentId) async {
    if (_isSaving) return false;
    return _save(
      () => _api.delete(ApiConstants.adminFaceEnrollment(studentId)),
      fallback: 'Gagal menghapus data wajah.',
    );
  }

  Future<void> _load(
    Future<void> Function() task, {
    required String fallback,
    void Function()? onError,
  }) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();
    try {
      await task();
    } on DioException catch (e) {
      _errorMessage = _messageOf(e) ?? fallback;
      onError?.call();
    } catch (_) {
      _errorMessage = fallback;
      onError?.call();
    }
    _isLoading = false;
    notifyListeners();
  }

  Future<bool> _save(Future<Response> Function() request, {required String fallback}) async {
    _isSaving = true;
    _errorMessage = null;
    _duplicates = const [];
    notifyListeners();
    var ok = false;
    try {
      await request();
      ok = true;
    } on DioException catch (e) {
      _errorMessage = _messageOf(e) ?? fallback;
      _duplicates = _duplicatesOf(e);
    } catch (_) {
      _errorMessage = fallback;
    }
    _isSaving = false;
    notifyListeners();
    return ok;
  }

  static List<dynamic> _list(Response response) =>
      (response.data['data'] as List<dynamic>?) ?? const [];

  static List<FaceDuplicate> _duplicatesOf(DioException e) {
    final body = e.response?.data;
    final data = e.response?.statusCode == 409 && body is Map ? body['data'] : null;
    final matches = data is Map ? data['matches'] : null;
    return [
      if (matches is List)
        for (final m in matches) FaceDuplicate.fromJson(m as Map<String, dynamic>),
    ];
  }

  static String? _messageOf(DioException e) {
    final body = e.response?.data;
    if (body is Map && body['message'] is String) return body['message'] as String;
    if (e.type == DioExceptionType.connectionError ||
        e.type == DioExceptionType.connectionTimeout ||
        e.type == DioExceptionType.receiveTimeout) {
      return 'Tidak bisa terhubung ke server. Periksa koneksi internet.';
    }
    return null;
  }
}
