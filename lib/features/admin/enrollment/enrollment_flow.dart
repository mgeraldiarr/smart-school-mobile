import '../../face_recognition/face_math.dart';

/// Logika alur pendaftaran wajah terpandu (lurus → kiri → kanan → kedip).
///
/// Murni Dart, tanpa kamera atau Flutter: layar mengirim pembacaan wajah tiap
/// frame lewat [EnrollmentFlow.onReading], lalu bereaksi pada sinyal yang
/// dikembalikan (ambil foto, atau kedip lolos). Dengan begitu seluruh aturan
/// alur bisa dites unit.

/// Angka toleransi. Boleh disetel saat uji perangkat; catat alasannya di sini.
class EnrollmentTuning {
  EnrollmentTuning._();

  /// Lurus: kepala tidak menoleh/menunduk lebih dari ini (derajat).
  static const double straightMaxYaw = 10;
  static const double straightMaxPitch = 15;

  /// Kiri/kanan: kepala menoleh minimal sejauh ini (derajat).
  static const double turnMinYaw = 25;

  /// Pose harus bertahan selama ini sebelum foto diambil.
  static const Duration holdDuration = Duration(milliseconds: 500);

  /// Lebar kotak wajah minimal, dibanding lebar frame.
  static const double minFaceWidthRatio = 0.30;

  /// Peluang mata terbuka dari ML Kit: di atas = terbuka, di bawah = tertutup.
  static const double eyeOpen = 0.8;
  static const double eyeClosed = 0.2;

  /// Mata harus terbuka lagi dalam waktu ini sejak menutup.
  static const Duration blinkWindow = Duration(seconds: 5);

  /// Setelah selama ini di satu langkah tanpa berhasil, tampilkan petunjuk.
  static const Duration slowHintAfter = Duration(seconds: 20);

  /// Sampel kiri/kanan harus mirip sampel lurus minimal sebesar ini
  /// (mencegah orang berganti di tengah alur).
  static const double minSampleSimilarity = 0.5;
}

/// Pembacaan satu frame dari ML Kit. Nilai null = ML Kit tidak tahu.
class FaceReading {
  final int faceCount;

  /// Lebar kotak wajah terbesar dibagi lebar frame (0..1).
  final double faceWidthRatio;
  final double? yaw;
  final double? pitch;
  final double? leftEyeOpen;
  final double? rightEyeOpen;

  const FaceReading({
    required this.faceCount,
    required this.faceWidthRatio,
    this.yaw,
    this.pitch,
    this.leftEyeOpen,
    this.rightEyeOpen,
  });
}

enum EnrollmentStep { straight, left, right, blink, done }

enum FlowSignal { none, capture, livenessPassed }

/// Apakah yaw dari ML Kit berarti siswa menoleh ke kiri DIRINYA, cukup jauh.
///
/// Satu-satunya tempat pemetaan arah. Yaw ML Kit diukur pada gambar mentah
/// yang tidak dicerminkan (hanya pratinjau kamera depan yang dicerminkan),
/// jadi tandanya sama di kedua kamera. `frontCamera` disimpan agar mudah
/// dibedakan bila uji perangkat membuktikan sebaliknya. WAJIB dicek di HP.
bool isTurnedToStudentLeft(double yaw, {required bool frontCamera}) {
  if (yaw.abs() < EnrollmentTuning.turnMinYaw) return false;
  return yaw > 0;
}

bool _isTurnedToStudentRight(double yaw, {required bool frontCamera}) =>
    isTurnedToStudentLeft(-yaw, frontCamera: frontCamera);

/// Sampel ke-1 dst. harus cukup mirip dengan sampel ke-0 (lurus).
bool samplesConsistent(
  List<List<double>> samples, {
  double minSimilarity = EnrollmentTuning.minSampleSimilarity,
}) {
  for (var i = 1; i < samples.length; i++) {
    if (cosineSimilarity(samples.first, samples[i]) < minSimilarity) return false;
  }
  return true;
}

enum _BlinkPhase { waitOpen, waitClosed, waitReopen }

class EnrollmentFlow {
  final bool frontCamera;

  /// Sumber waktu; tes memakai jam palsu.
  final DateTime Function() now;

  EnrollmentFlow({required this.frontCamera, this.now = DateTime.now}) {
    _stepStart = now();
  }

  DateTime _now() => now();

  EnrollmentStep _step = EnrollmentStep.straight;
  String? _warning;
  DateTime? _holdStart;
  late DateTime _stepStart;
  bool _awaitingSample = false;
  _BlinkPhase _blink = _BlinkPhase.waitOpen;
  DateTime? _closedAt;

  EnrollmentStep get step => _step;
  String? get warning => _warning;

  String get instruction => switch (_step) {
    EnrollmentStep.straight => 'Lihat lurus ke kamera',
    EnrollmentStep.left => 'Toleh ke kiri perlahan',
    EnrollmentStep.right => 'Toleh ke kanan perlahan',
    EnrollmentStep.blink => 'Kedipkan mata',
    EnrollmentStep.done => 'Selesai',
  };

  FlowSignal onReading(FaceReading r) {
    if (_step == EnrollmentStep.done || _awaitingSample) return FlowSignal.none;

    final faceProblem = _faceProblem(r);
    if (faceProblem != null) {
      _warning = faceProblem;
      _holdStart = null;
      return FlowSignal.none;
    }

    final signal = _step == EnrollmentStep.blink ? _onBlinkReading(r) : _onPoseReading(r);
    if (signal == FlowSignal.none) {
      _warning = _now().difference(_stepStart) > EnrollmentTuning.slowHintAfter
          ? 'Pastikan cahaya cukup dan wajah terlihat jelas'
          : null;
    } else {
      _warning = null;
    }
    return signal;
  }

  /// Foto sampel berhasil diproses: lanjut ke langkah berikutnya.
  void onSampleAccepted() {
    _awaitingSample = false;
    _holdStart = null;
    _step = EnrollmentStep.values[_step.index + 1];
    _stepStart = _now();
  }

  /// Foto sampel gagal (tidak ada wajah / lebih dari satu): ulangi langkah ini.
  void onSampleRejected() {
    _awaitingSample = false;
    _holdStart = null;
  }

  void restart() {
    _step = EnrollmentStep.straight;
    _warning = null;
    _holdStart = null;
    _awaitingSample = false;
    _blink = _BlinkPhase.waitOpen;
    _closedAt = null;
    _stepStart = _now();
  }

  String? _faceProblem(FaceReading r) {
    if (r.faceCount == 0) return 'Arahkan kamera ke wajah siswa';
    if (r.faceCount > 1) return 'Pastikan hanya satu wajah di kamera';
    if (r.faceWidthRatio < EnrollmentTuning.minFaceWidthRatio) return 'Dekatkan kamera';
    return null;
  }

  FlowSignal _onPoseReading(FaceReading r) {
    if (!_poseReached(r)) {
      _holdStart = null;
      return FlowSignal.none;
    }
    final now = _now();
    final start = _holdStart ??= now;
    if (now.difference(start) < EnrollmentTuning.holdDuration) return FlowSignal.none;

    _awaitingSample = true;
    return FlowSignal.capture;
  }

  bool _poseReached(FaceReading r) {
    final yaw = r.yaw;
    if (yaw == null) return false;
    return switch (_step) {
      EnrollmentStep.straight =>
        r.pitch != null &&
            yaw.abs() < EnrollmentTuning.straightMaxYaw &&
            r.pitch!.abs() < EnrollmentTuning.straightMaxPitch,
      EnrollmentStep.left => isTurnedToStudentLeft(yaw, frontCamera: frontCamera),
      EnrollmentStep.right => _isTurnedToStudentRight(yaw, frontCamera: frontCamera),
      _ => false,
    };
  }

  /// Kedip = kedua mata terbuka → tertutup → terbuka lagi dalam [blinkWindow].
  FlowSignal _onBlinkReading(FaceReading r) {
    final left = r.leftEyeOpen, right = r.rightEyeOpen;
    if (left == null || right == null) return FlowSignal.none;
    final open = left > EnrollmentTuning.eyeOpen && right > EnrollmentTuning.eyeOpen;
    final closed = left < EnrollmentTuning.eyeClosed && right < EnrollmentTuning.eyeClosed;
    final now = _now();

    switch (_blink) {
      case _BlinkPhase.waitOpen:
        if (open) _blink = _BlinkPhase.waitClosed;
      case _BlinkPhase.waitClosed:
        if (closed) {
          _blink = _BlinkPhase.waitReopen;
          _closedAt = now;
        }
      case _BlinkPhase.waitReopen:
        if (now.difference(_closedAt!) > EnrollmentTuning.blinkWindow) {
          // Terlalu lama tertutup: bukan kedip. Mulai lagi dari mata terbuka.
          _blink = open ? _BlinkPhase.waitClosed : _BlinkPhase.waitOpen;
          _closedAt = null;
        } else if (open) {
          _step = EnrollmentStep.done;
          return FlowSignal.livenessPassed;
        }
    }
    return FlowSignal.none;
  }
}
