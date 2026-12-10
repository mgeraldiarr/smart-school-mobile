/// Logika alur pendaftaran wajah terpandu: lihat lurus, toleh ke satu sisi,
/// lalu ke sisi sebaliknya. Sisi mana pun boleh lebih dulu.
///
/// Murni Dart, tanpa kamera atau Flutter: layar mengirim pembacaan wajah tiap
/// frame lewat [EnrollmentFlow.onReading], lalu mengambil foto saat diminta.
/// Dengan begitu seluruh aturan alur bisa dites unit.
///
/// Tidak ada langkah kedip. Gerakan menoleh ke dua arah sudah membuktikan wajah
/// hidup (foto cetak tidak bisa melakukannya), dan admin menyaksikan langsung.
library;

/// Angka toleransi. Boleh disetel saat uji perangkat; catat alasannya di sini.
class EnrollmentTuning {
  EnrollmentTuning._();

  /// Lurus: kepala tidak menoleh/menunduk lebih dari ini (derajat). Batas
  /// tunduk longgar karena bergantung pada tinggi HP yang dipegang admin.
  static const double straightMaxYaw = 15;
  static const double straightMaxPitch = 25;

  /// Batas tunduk setelah [relaxPitchAfter], supaya alur tidak pernah macet di
  /// sini. Guru nanti memindai dari sudut yang kurang lebih sama.
  static const double relaxedMaxPitch = 45;
  static const Duration relaxPitchAfter = Duration(seconds: 5);

  /// Menoleh dihitung dari posisi lurus siswa, bukan dari angka nol kamera.
  /// Terlalu jauh membuat foto kurang mirip wajah depan.
  static const double turnMinYaw = 15;
  static const double turnMaxYaw = 40;

  /// Pose harus bertahan selama ini sebelum foto diambil.
  static const Duration straightHold = Duration(milliseconds: 400);
  static const Duration turnHold = Duration(milliseconds: 200);

  /// Pembacaan meleset sesaat (goyang, satu frame buram) tidak mengulang hitungan.
  static const Duration poseLossTolerance = Duration(milliseconds: 250);

  /// Lebar kotak wajah minimal, dibanding lebar frame.
  static const double minFaceWidthRatio = 0.25;

  /// Jeda sebelum petunjuk pose muncul, supaya tidak mengganggu yang lancar.
  static const Duration hintAfter = Duration(seconds: 2);

  /// Setelah selama ini di satu langkah tanpa berhasil, tampilkan petunjuk cahaya.
  static const Duration slowHintAfter = Duration(seconds: 15);

  /// Foto menoleh yang kemiripannya di bawah ini terhadap foto lurus diambil
  /// ulang, paling banyak [maxSampleRetries] kali per langkah. Setelah itu foto
  /// diterima tetapi ditandai agar diperiksa admin.
  static const double minSampleSimilarity = 0.35;
  static const int maxSampleRetries = 2;
}

/// Pembacaan satu frame dari ML Kit. Nilai null = ML Kit tidak tahu.
class FaceReading {
  final int faceCount;

  /// Lebar kotak wajah terbesar dibagi lebar frame (0..1).
  final double faceWidthRatio;

  /// Menoleh (derajat). Tandanya membedakan sisi.
  final double? yaw;

  /// Positif = mendongak, negatif = menunduk (derajat).
  final double? pitch;

  const FaceReading({
    required this.faceCount,
    required this.faceWidthRatio,
    this.yaw,
    this.pitch,
  });
}

enum EnrollmentStep { straight, firstTurn, secondTurn, done }

enum FlowSignal { none, capture }

class EnrollmentFlow {
  /// Sumber waktu; tes memakai jam palsu.
  final DateTime Function() now;

  EnrollmentFlow({this.now = DateTime.now}) {
    _stepStart = now();
  }

  EnrollmentStep _step = EnrollmentStep.straight;
  String? _warning;
  late DateTime _stepStart;
  DateTime? _holdStart;
  DateTime? _lastPoseOk;
  bool _awaitingSample = false;
  int _retries = 0;

  /// Yaw siswa saat melihat lurus; acuan untuk menghitung seberapa jauh menoleh.
  double _straightYaw = 0;
  double _lastYaw = 0;

  /// Sisi yang sudah difoto: 1 atau -1, 0 bila belum ada.
  int _firstSide = 0;

  final Set<int> _doubtfulSamples = {};

  EnrollmentStep get step => _step;
  String? get warning => _warning;

  /// Pose sudah benar dan sedang ditahan.
  bool get isHolding => _holdStart != null;

  /// Indeks foto yang tetap kurang mirip setelah diulang; admin perlu memeriksanya.
  Set<int> get doubtfulSamples => Set.unmodifiable(_doubtfulSamples);

  String get instruction => switch (_step) {
    EnrollmentStep.straight => 'Lihat lurus ke kamera',
    EnrollmentStep.firstTurn => 'Toleh pelan ke samping',
    EnrollmentStep.secondTurn => 'Sekarang toleh ke sisi sebaliknya',
    EnrollmentStep.done => 'Selesai',
  };

  FlowSignal onReading(FaceReading r) {
    if (_step == EnrollmentStep.done || _awaitingSample) return FlowSignal.none;

    final problem = _faceProblem(r) ?? _poseProblem(r);
    final time = now();

    if (problem != null) {
      final lastOk = _lastPoseOk;
      if (lastOk == null || time.difference(lastOk) > EnrollmentTuning.poseLossTolerance) {
        _holdStart = null;
      }
      _warning = _visibleWarning(problem, time);
      return FlowSignal.none;
    }

    _warning = null;
    _lastPoseOk = time;
    final start = _holdStart ??= time;
    final hold = _step == EnrollmentStep.straight
        ? EnrollmentTuning.straightHold
        : EnrollmentTuning.turnHold;
    if (time.difference(start) < hold) return FlowSignal.none;

    _lastYaw = r.yaw!;
    _awaitingSample = true;
    return FlowSignal.capture;
  }

  /// Foto berhasil diproses. [similarity] = kemiripan dengan foto lurus (null
  /// untuk foto lurus itu sendiri). False berarti fotonya harus diambil ulang.
  bool onSample({double? similarity}) {
    final doubtful = similarity != null && similarity < EnrollmentTuning.minSampleSimilarity;
    if (doubtful && _retries < EnrollmentTuning.maxSampleRetries) {
      _retries++;
      onSampleRejected();
      return false;
    }
    if (doubtful) _doubtfulSamples.add(_step.index);

    if (_step == EnrollmentStep.straight) {
      _straightYaw = _lastYaw;
    } else if (_step == EnrollmentStep.firstTurn) {
      _firstSide = (_lastYaw - _straightYaw) > 0 ? 1 : -1;
    }
    _step = EnrollmentStep.values[_step.index + 1];
    _stepStart = now();
    _retries = 0;
    _resetPose();
    return true;
  }

  /// Foto gagal, atau kamera sempat terputus: ulangi langkah ini saja.
  void onSampleRejected() => _resetPose();

  void _resetPose() {
    _awaitingSample = false;
    _holdStart = null;
    _lastPoseOk = null;
    _warning = null;
  }

  static const _urgentProblems = {
    'Arahkan kamera ke wajah siswa',
    'Pastikan hanya satu wajah di kamera',
    'Dekatkan kamera',
    'Terlalu jauh, kembali sedikit',
  };

  /// Masalah kamera tampil langsung; petunjuk pose menunggu sebentar.
  String? _visibleWarning(String problem, DateTime time) {
    if (_urgentProblems.contains(problem)) return problem;
    final elapsed = time.difference(_stepStart);
    if (elapsed > EnrollmentTuning.slowHintAfter) {
      return '$problem. Pastikan cahaya cukup';
    }
    return elapsed > EnrollmentTuning.hintAfter ? problem : null;
  }

  String? _faceProblem(FaceReading r) {
    if (r.faceCount == 0 || r.yaw == null) return 'Arahkan kamera ke wajah siswa';
    if (r.faceCount > 1) return 'Pastikan hanya satu wajah di kamera';
    if (r.faceWidthRatio < EnrollmentTuning.minFaceWidthRatio) return 'Dekatkan kamera';
    return null;
  }

  String? _poseProblem(FaceReading r) {
    if (_step == EnrollmentStep.straight) {
      if (r.yaw!.abs() > EnrollmentTuning.straightMaxYaw) return 'Hadapkan wajah ke kamera';
      final relaxed = now().difference(_stepStart) > EnrollmentTuning.relaxPitchAfter;
      final maxPitch = relaxed ? EnrollmentTuning.relaxedMaxPitch : EnrollmentTuning.straightMaxPitch;
      final pitch = r.pitch ?? 0;
      if (pitch < -maxPitch) return 'Angkat dagu sedikit';
      if (pitch > maxPitch) return 'Turunkan dagu sedikit';
      return null;
    }

    final turn = r.yaw! - _straightYaw;
    if (turn.abs() < EnrollmentTuning.turnMinYaw) return 'Toleh sedikit lagi';
    if (turn.sign == _firstSide) return 'Toleh ke sisi sebaliknya';
    if (turn.abs() > EnrollmentTuning.turnMaxYaw) return 'Terlalu jauh, kembali sedikit';
    return null;
  }
}
