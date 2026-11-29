import 'package:flutter_test/flutter_test.dart';
import 'package:smart_school_mobile/features/admin/enrollment/enrollment_flow.dart';

/// Jam palsu yang bisa dimajukan, supaya syarat "bertahan 0,5 detik" dan
/// batas waktu kedip bisa dites tanpa menunggu.
class FakeClock {
  DateTime now = DateTime(2026, 11, 27, 9);
  void advance(Duration d) => now = now.add(d);
}

FaceReading reading({
  int faceCount = 1,
  double faceWidthRatio = 0.45,
  double? yaw = 0,
  double? pitch = 0,
  double? leftEyeOpen = 0.95,
  double? rightEyeOpen = 0.95,
}) => FaceReading(
  faceCount: faceCount,
  faceWidthRatio: faceWidthRatio,
  yaw: yaw,
  pitch: pitch,
  leftEyeOpen: leftEyeOpen,
  rightEyeOpen: rightEyeOpen,
);

/// Yaw yang dianggap menoleh ke kiri / kanan siswa untuk kamera tertentu.
double leftYaw(bool front) =>
    isTurnedToStudentLeft(30, frontCamera: front) ? 30 : -30;
double rightYaw(bool front) => -leftYaw(front);

void main() {
  late FakeClock clock;
  late EnrollmentFlow flow;

  setUp(() {
    clock = FakeClock();
    flow = EnrollmentFlow(frontCamera: false, now: () => clock.now);
  });

  /// Tahan pose sampai foto diminta, lalu anggap sampel diterima.
  void captureStep(FaceReading pose) {
    expect(flow.onReading(pose), FlowSignal.none);
    clock.advance(EnrollmentTuning.holdDuration);
    expect(flow.onReading(pose), FlowSignal.capture);
    flow.onSampleAccepted();
  }

  test('pose lurus harus bertahan 500 ms sebelum foto diambil', () {
    expect(flow.step, EnrollmentStep.straight);
    expect(flow.onReading(reading()), FlowSignal.none);

    clock.advance(const Duration(milliseconds: 499));
    expect(flow.onReading(reading()), FlowSignal.none);

    clock.advance(const Duration(milliseconds: 1));
    expect(flow.onReading(reading()), FlowSignal.capture);
  });

  test('pose yang terputus mengulang hitungan bertahan', () {
    flow.onReading(reading());
    clock.advance(const Duration(milliseconds: 400));
    flow.onReading(reading(yaw: 20)); // Tidak lurus lagi.
    clock.advance(const Duration(milliseconds: 200));

    expect(flow.onReading(reading()), FlowSignal.none);
  });

  test('dua wajah: langkah tidak maju dan ada peringatan', () {
    flow.onReading(reading(faceCount: 2));
    clock.advance(const Duration(seconds: 1));

    expect(flow.onReading(reading(faceCount: 2)), FlowSignal.none);
    expect(flow.warning, 'Pastikan hanya satu wajah di kamera');
  });

  test('wajah terlalu kecil: minta dekatkan kamera', () {
    expect(flow.onReading(reading(faceWidthRatio: 0.2)), FlowSignal.none);
    expect(flow.warning, 'Dekatkan kamera');
  });

  test('tanpa wajah: peringatan, tidak crash', () {
    expect(flow.onReading(reading(faceCount: 0)), FlowSignal.none);
    expect(flow.warning, isNotNull);
  });

  test('setelah capture, tidak ada capture lagi sampai hasil sampel diketahui', () {
    flow.onReading(reading());
    clock.advance(EnrollmentTuning.holdDuration);
    expect(flow.onReading(reading()), FlowSignal.capture);

    clock.advance(const Duration(seconds: 1));
    expect(flow.onReading(reading()), FlowSignal.none);
  });

  test('sampel ditolak: tetap di langkah yang sama dan bisa capture lagi', () {
    flow.onReading(reading());
    clock.advance(EnrollmentTuning.holdDuration);
    flow.onReading(reading());

    flow.onSampleRejected();

    expect(flow.step, EnrollmentStep.straight);
    flow.onReading(reading());
    clock.advance(EnrollmentTuning.holdDuration);
    expect(flow.onReading(reading()), FlowSignal.capture);
  });

  test('urutan langkah: lurus, kiri, kanan, kedip', () {
    captureStep(reading());
    expect(flow.step, EnrollmentStep.left);
    captureStep(reading(yaw: leftYaw(false)));
    expect(flow.step, EnrollmentStep.right);
    captureStep(reading(yaw: rightYaw(false)));
    expect(flow.step, EnrollmentStep.blink);
  });

  test('langkah kiri tidak terpicu oleh menoleh ke kanan', () {
    captureStep(reading());

    flow.onReading(reading(yaw: rightYaw(false)));
    clock.advance(const Duration(seconds: 1));

    expect(flow.onReading(reading(yaw: rightYaw(false))), FlowSignal.none);
    expect(flow.step, EnrollmentStep.left);
  });

  // Yaw ML Kit diukur pada gambar mentah yang tidak dicerminkan (hanya
  // pratinjau kamera depan yang dicerminkan), jadi tandanya sama di kedua
  // kamera. Arah sebenarnya tetap wajib dicek di HP.
  test('arah kiri siswa sama untuk kamera depan dan belakang', () {
    expect(
      isTurnedToStudentLeft(30, frontCamera: true),
      isTurnedToStudentLeft(30, frontCamera: false),
    );
    expect(isTurnedToStudentLeft(30, frontCamera: false), isTrue);
    expect(isTurnedToStudentLeft(-30, frontCamera: false), isFalse);
    expect(isTurnedToStudentLeft(10, frontCamera: true), isFalse);
    expect(isTurnedToStudentLeft(10, frontCamera: false), isFalse);
  });

  group('kedip', () {
    setUp(() {
      captureStep(reading());
      captureStep(reading(yaw: leftYaw(false)));
      captureStep(reading(yaw: rightYaw(false)));
    });

    test('terbuka, tertutup, terbuka dalam 5 detik: lolos', () {
      expect(flow.onReading(reading()), FlowSignal.none);
      clock.advance(const Duration(milliseconds: 200));
      expect(
        flow.onReading(reading(leftEyeOpen: 0.05, rightEyeOpen: 0.1)),
        FlowSignal.none,
      );
      clock.advance(const Duration(milliseconds: 200));

      expect(flow.onReading(reading()), FlowSignal.livenessPassed);
      expect(flow.step, EnrollmentStep.done);
    });

    test('satu mata saja yang menutup tidak dihitung kedip', () {
      flow.onReading(reading());
      flow.onReading(reading(leftEyeOpen: 0.05, rightEyeOpen: 0.9));

      expect(flow.onReading(reading()), FlowSignal.none);
      expect(flow.step, EnrollmentStep.blink);
    });

    test('mata tertutup lebih dari 5 detik: deteksi kedip diulang', () {
      flow.onReading(reading());
      flow.onReading(reading(leftEyeOpen: 0.05, rightEyeOpen: 0.05));
      clock.advance(const Duration(seconds: 6));

      expect(flow.onReading(reading()), FlowSignal.none);
      expect(flow.step, EnrollmentStep.blink);

      // Kedip normal setelahnya tetap bisa lolos.
      flow.onReading(reading(leftEyeOpen: 0.05, rightEyeOpen: 0.05));
      clock.advance(const Duration(milliseconds: 300));
      expect(flow.onReading(reading()), FlowSignal.livenessPassed);
    });

    test('mata sudah tertutup sejak awal tidak langsung lolos', () {
      flow.onReading(reading(leftEyeOpen: 0.05, rightEyeOpen: 0.05));

      expect(flow.onReading(reading()), FlowSignal.none);
    });
  });

  test('nilai null dari ML Kit: tidak maju, tidak crash', () {
    expect(flow.onReading(reading(yaw: null)), FlowSignal.none);
    clock.advance(const Duration(seconds: 1));
    expect(flow.onReading(reading(pitch: null)), FlowSignal.none);
    expect(
      flow.onReading(reading(leftEyeOpen: null, rightEyeOpen: null)),
      isA<FlowSignal>(),
    );
  });

  test('lebih dari 20 detik di satu langkah: petunjuk soal cahaya', () {
    flow.onReading(reading(yaw: 40));
    clock.advance(const Duration(seconds: 21));
    flow.onReading(reading(yaw: 40));

    expect(flow.warning, contains('cahaya'));
  });

  test('restart kembali ke langkah lurus', () {
    captureStep(reading());
    flow.restart();

    expect(flow.step, EnrollmentStep.straight);
  });

  group('samplesConsistent', () {
    test('tiga sampel identik: konsisten', () {
      final v = [1.0, 0.0, 0.0];
      expect(samplesConsistent([v, v, v]), isTrue);
    });

    test('satu sampel tegak lurus terhadap sampel lurus: tidak konsisten', () {
      expect(
        samplesConsistent([
          [1.0, 0.0, 0.0],
          [0.9, 0.1, 0.0],
          [0.0, 1.0, 0.0],
        ]),
        isFalse,
      );
    });
  });
}
