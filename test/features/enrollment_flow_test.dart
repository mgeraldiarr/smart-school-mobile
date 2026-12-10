import 'package:flutter_test/flutter_test.dart';
import 'package:smart_school_mobile/features/admin/enrollment/enrollment_flow.dart';
import 'package:smart_school_mobile/features/admin/enrollment/enrollment_voice.dart';

/// Jam palsu yang bisa dimajukan, supaya syarat "bertahan" bisa dites tanpa menunggu.
class FakeClock {
  DateTime now = DateTime(2026, 11, 27, 9);
  void advance(Duration d) => now = now.add(d);
}

FaceReading reading({
  int faceCount = 1,
  double faceWidthRatio = 0.45,
  double? yaw = 0,
  double? pitch = 0,
}) => FaceReading(faceCount: faceCount, faceWidthRatio: faceWidthRatio, yaw: yaw, pitch: pitch);

void main() {
  late FakeClock clock;
  late EnrollmentFlow flow;

  setUp(() {
    clock = FakeClock();
    flow = EnrollmentFlow(now: () => clock.now);
  });

  /// Tahan pose sampai foto diminta.
  void holdUntilCapture(FaceReading pose) {
    expect(flow.onReading(pose), FlowSignal.none);
    clock.advance(EnrollmentTuning.straightHold);
    expect(flow.onReading(pose), FlowSignal.capture);
  }

  void captureStep(FaceReading pose, {double? similarity}) {
    holdUntilCapture(pose);
    expect(flow.onSample(similarity: similarity), isTrue);
  }

  group('lurus', () {
    test('pose harus bertahan sebelum foto diambil', () {
      expect(flow.onReading(reading()), FlowSignal.none);
      clock.advance(const Duration(milliseconds: 399));
      expect(flow.onReading(reading()), FlowSignal.none);
      expect(flow.isHolding, isTrue);

      clock.advance(const Duration(milliseconds: 1));
      expect(flow.onReading(reading()), FlowSignal.capture);
    });

    test('goyang sesaat tidak mengulang hitungan', () {
      flow.onReading(reading());
      clock.advance(const Duration(milliseconds: 200));
      flow.onReading(reading(yaw: 20));
      clock.advance(const Duration(milliseconds: 200));

      expect(flow.onReading(reading()), FlowSignal.capture);
    });

    test('pose yang benar-benar terputus mengulang hitungan', () {
      flow.onReading(reading());
      clock.advance(const Duration(milliseconds: 300));
      flow.onReading(reading(yaw: 30));
      clock.advance(const Duration(milliseconds: 200));

      expect(flow.onReading(reading()), FlowSignal.none);
    });

    test('HP sejajar wajah dengan kepala agak menunduk tetap diterima', () {
      captureStep(reading(pitch: -22));
      expect(flow.step, EnrollmentStep.firstTurn);
    });

    test('terlalu menunduk: ada petunjuk, lalu batas dilonggarkan supaya tidak macet', () {
      flow.onReading(reading(pitch: -35));
      clock.advance(const Duration(seconds: 3));
      flow.onReading(reading(pitch: -35));
      expect(flow.warning, 'Angkat dagu sedikit');

      clock.advance(const Duration(seconds: 3));
      holdUntilCapture(reading(pitch: -35));
    });

    test('mendongak memberi petunjuk sebaliknya', () {
      clock.advance(const Duration(seconds: 3));
      flow.onReading(reading(pitch: 40));
      expect(flow.warning, 'Turunkan dagu sedikit');
    });
  });

  group('menoleh', () {
    for (final side in [1, -1]) {
      test('sisi mana pun boleh lebih dulu (arah $side)', () {
        captureStep(reading());
        captureStep(reading(yaw: 18.0 * side));
        expect(flow.step, EnrollmentStep.secondTurn);
        captureStep(reading(yaw: -18.0 * side));
        expect(flow.step, EnrollmentStep.done);
      });
    }

    test('sisi yang sama tidak dihitung dua kali', () {
      captureStep(reading());
      captureStep(reading(yaw: 20));

      clock.advance(const Duration(seconds: 3));
      flow.onReading(reading(yaw: 20));
      clock.advance(const Duration(seconds: 1));

      expect(flow.onReading(reading(yaw: 20)), FlowSignal.none);
      expect(flow.warning, 'Toleh ke sisi sebaliknya');
    });

    test('dihitung dari posisi lurus siswa, bukan dari nol kamera', () {
      captureStep(reading(yaw: 10));

      flow.onReading(reading(yaw: 20)); // Baru menoleh 10 derajat.
      clock.advance(const Duration(seconds: 1));
      expect(flow.onReading(reading(yaw: 20)), FlowSignal.none);

      captureStep(reading(yaw: -6)); // Menoleh 16 derajat.
    });

    test('terlalu jauh: minta kembali, tidak difoto', () {
      captureStep(reading());
      flow.onReading(reading(yaw: 55));
      clock.advance(const Duration(seconds: 1));

      expect(flow.onReading(reading(yaw: 55)), FlowSignal.none);
      expect(flow.warning, 'Terlalu jauh, kembali sedikit');
    });
  });

  group('masalah kamera', () {
    test('dua wajah, wajah kecil, dan tanpa wajah langsung diberi tahu', () {
      flow.onReading(reading(faceCount: 2));
      expect(flow.warning, 'Pastikan hanya satu wajah di kamera');
      flow.onReading(reading(faceWidthRatio: 0.2));
      expect(flow.warning, 'Dekatkan kamera');
      flow.onReading(reading(faceCount: 0));
      expect(flow.warning, 'Arahkan kamera ke wajah siswa');
      flow.onReading(reading(yaw: null));
      expect(flow.warning, 'Arahkan kamera ke wajah siswa');
      expect(flow.step, EnrollmentStep.straight);
    });

    test('terlalu lama di satu langkah: petunjuk soal cahaya', () {
      clock.advance(const Duration(seconds: 16));
      flow.onReading(reading(yaw: 40));

      expect(flow.warning, contains('cahaya'));
    });
  });

  group('hasil foto', () {
    test('tidak ada permintaan foto baru sebelum hasilnya diketahui', () {
      holdUntilCapture(reading());
      clock.advance(const Duration(seconds: 1));
      expect(flow.onReading(reading()), FlowSignal.none);
    });

    test('foto gagal: hanya langkah itu yang diulang', () {
      captureStep(reading());
      holdUntilCapture(reading(yaw: 20));
      flow.onSampleRejected();

      expect(flow.step, EnrollmentStep.firstTurn);
      captureStep(reading(yaw: 20), similarity: 0.6);
    });

    test('foto kurang mirip diulang dua kali, lalu diterima dengan tanda', () {
      captureStep(reading());
      for (var i = 0; i < EnrollmentTuning.maxSampleRetries; i++) {
        holdUntilCapture(reading(yaw: 20));
        expect(flow.onSample(similarity: 0.1), isFalse);
        expect(flow.step, EnrollmentStep.firstTurn);
      }
      captureStep(reading(yaw: 20), similarity: 0.1);

      expect(flow.step, EnrollmentStep.secondTurn);
      expect(flow.doubtfulSamples, {1});

      captureStep(reading(yaw: -20), similarity: 0.6);
      expect(flow.doubtfulSamples, {1});
    });
  });

  group('suara', () {
    late List<String> spoken;
    late VoicePrompter prompter;

    setUp(() {
      spoken = [];
      prompter = VoicePrompter(speak: spoken.add, now: () => clock.now);
    });

    test('instruksi diucapkan sekali per langkah', () {
      prompter.update('Lihat lurus ke kamera', null);
      prompter.update('Lihat lurus ke kamera', null);
      prompter.update('Toleh pelan ke samping', null);

      expect(spoken, ['Lihat lurus ke kamera', 'Toleh pelan ke samping']);
    });

    test('petunjuk diberi jeda dan tidak diulang terus', () {
      prompter.update('Lurus', 'Dekatkan kamera');
      prompter.update('Lurus', 'Dekatkan kamera');
      expect(spoken, ['Lurus']);

      clock.advance(const Duration(seconds: 3));
      prompter.update('Lurus', 'Dekatkan kamera');
      clock.advance(const Duration(seconds: 3));
      prompter.update('Lurus', 'Dekatkan kamera');
      expect(spoken, ['Lurus', 'Dekatkan kamera']);

      clock.advance(const Duration(seconds: 4));
      prompter.update('Lurus', 'Dekatkan kamera');
      expect(spoken, hasLength(3));
    });
  });
}
