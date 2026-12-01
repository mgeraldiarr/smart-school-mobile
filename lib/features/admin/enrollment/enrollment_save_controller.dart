import 'package:flutter/foundation.dart';

/// Satu sampel hasil pendaftaran: embedding untuk server, thumbnail untuk layar.
class EnrollmentSample {
  final List<double> embedding;
  final Uint8List cropPng;

  const EnrollmentSample(this.embedding, this.cropPng);
}

/// Menyimpan sampel pendaftaran sampai berhasil dikirim. Kalau jaringan putus
/// saat Simpan, sampel tidak hilang, jadi admin cukup menekan Simpan lagi
/// tanpa memotret ulang.
class EnrollmentSaveController extends ChangeNotifier {
  /// Pengirim ke server, misalnya `AdminProvider.enroll` untuk satu siswa.
  final Future<bool> Function(List<List<double>> embeddings) save;

  EnrollmentSaveController({required this.save});

  final List<EnrollmentSample> _samples = [];
  bool _isSaving = false;
  bool _saved = false;
  bool _failed = false;

  List<EnrollmentSample> get samples => List.unmodifiable(_samples);
  bool get isSaving => _isSaving;
  bool get saved => _saved;

  /// Sudah pernah gagal dikirim dan sampel masih ada.
  bool get canRetry => _failed && _samples.isNotEmpty && !_isSaving && !_saved;

  void addSample(List<double> embedding, Uint8List cropPng) {
    _samples.add(EnrollmentSample(embedding, cropPng));
    notifyListeners();
  }

  void clear() {
    _samples.clear();
    _failed = false;
    _saved = false;
    notifyListeners();
  }

  /// Kirim sekali. Panggilan saat masih mengirim langsung ditolak (false).
  Future<bool> submit() async {
    if (_isSaving || _saved || _samples.isEmpty) return false;
    _isSaving = true;
    notifyListeners();

    final ok = await save([for (final s in _samples) s.embedding]);

    _isSaving = false;
    _saved = ok;
    _failed = !ok;
    notifyListeners();
    return ok;
  }
}
