import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../../../core/constants/api_constants.dart';
import '../../../core/network/api_service.dart';
import '../../face_recognition/face_embedder.dart';
import '../models/attendance_session.dart';
import '../models/face_gallery.dart';

enum ScanOutcome { recorded, alreadyRecorded, failed }

class ScanSubmission {
  final ScanOutcome outcome;
  final String message;
  final String? checkInTime; // "07.31"

  const ScanSubmission(this.outcome, this.message, {this.checkInTime});
}

/// Scan wajah guru untuk satu jadwal: unduh galeri kelas, cocokkan di HP,
/// lalu kirim siswa yang dikonfirmasi guru ke POST /attendance/face-scan.
class FaceAttendanceController extends ChangeNotifier {
  final int scheduleId;
  final ApiService _api;
  final String appModelVersion;

  FaceAttendanceController({
    required this.scheduleId,
    ApiService? api,
    this.appModelVersion = FaceEmbedder.modelVersion,
  }) : _api = api ?? ApiService();

  FaceGallery? _gallery;
  bool _isLoading = false;
  String? _errorMessage;

  FaceGallery? get gallery => _gallery;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;

  Future<void> load() async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();
    try {
      final response = await _api.get(
        ApiConstants.faceEmbeddings,
        queryParameters: {'schedule_id': scheduleId},
      );
      final gallery = FaceGallery.fromJson(response.data['data'] as Map<String, dynamic>);
      if (gallery.modelVersion != appModelVersion) {
        _errorMessage = 'Versi model wajah di server (${gallery.modelVersion}) berbeda dengan '
            'aplikasi ($appModelVersion). Perbarui aplikasi.';
      } else {
        _gallery = gallery;
      }
    } on DioException catch (e) {
      _errorMessage = _messageOf(e) ?? 'Gagal memuat data wajah kelas. Periksa koneksi ke server.';
    } catch (_) {
      _errorMessage = 'Terjadi kesalahan saat memuat data wajah kelas.';
    }
    _isLoading = false;
    notifyListeners();
  }

  bool _disposed = false;

  // Layar bisa ditutup saat galeri masih dimuat.
  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  FaceIdentification identify(List<double> embedding) =>
      _gallery?.identify(embedding) ?? const FaceIdentification(null, 0);

  Future<ScanSubmission> submit(GalleryStudent student, double similarity) async {
    try {
      final response = await _api.post(ApiConstants.faceScan, data: {
        'student_id': student.id,
        'schedule_id': scheduleId,
        'confidence_score': similarity,
      });
      _markHadir(student);
      final body = response.data as Map;
      return ScanSubmission(
        ScanOutcome.recorded,
        body['message']?.toString() ?? '${student.name} tercatat hadir.',
        checkInTime: _hhmm((body['data'] as Map?)?['check_in_time']),
      );
    } on DioException catch (e) {
      final body = e.response?.data;
      if (e.response?.statusCode == 409 && body is Map) {
        student.status = AttendanceStatus.fromApi((body['data'] as Map?)?['status']?.toString());
        notifyListeners();
        return ScanSubmission(
          ScanOutcome.alreadyRecorded,
          _messageOf(e) ?? '${student.name} sudah tercatat sebelumnya.',
          checkInTime: _hhmm((body['data'] as Map?)?['check_in_time']),
        );
      }
      return ScanSubmission(
        ScanOutcome.failed,
        _messageOf(e) ?? 'Gagal menyimpan presensi. Periksa koneksi ke server.',
      );
    } catch (_) {
      return const ScanSubmission(ScanOutcome.failed, 'Terjadi kesalahan saat menyimpan presensi.');
    }
  }

  void _markHadir(GalleryStudent student) {
    student.status = AttendanceStatus.hadir;
    notifyListeners();
  }

  /// "07:31:12" -> "07.31".
  static String? _hhmm(Object? raw) {
    final s = raw?.toString();
    if (s == null || s.length < 5) return null;
    return s.substring(0, 5).replaceAll(':', '.');
  }

  static String? _messageOf(DioException e) {
    final body = e.response?.data;
    if (body is Map && body['message'] is String) return body['message'] as String;
    return null;
  }
}
