import 'package:flutter_test/flutter_test.dart';
import 'package:smart_school_mobile/features/face_recognition/face_capture_pipeline.dart';

void main() {
  group('checkFaceCount', () {
    test('tanpa wajah selalu gagal', () {
      expect(checkFaceCount(0, requireSingleFace: true), CaptureFailure.noFace);
      expect(checkFaceCount(0, requireSingleFace: false), CaptureFailure.noFace);
    });

    test('dua wajah ditolak saat pendaftaran (wajib satu wajah)', () {
      expect(
        checkFaceCount(2, requireSingleFace: true),
        CaptureFailure.multipleFaces,
      );
    });

    test('dua wajah boleh di prototipe (dipakai yang terbesar)', () {
      expect(checkFaceCount(2, requireSingleFace: false), isNull);
    });

    test('satu wajah lolos', () {
      expect(checkFaceCount(1, requireSingleFace: true), isNull);
    });
  });

  test('competingFaces mengabaikan orang di latar belakang', () {
    expect(competingFaces([]), 0);
    expect(competingFaces([200, 60]), 1);
    expect(competingFaces([200, 150, 40]), 2);
  });

  test('largestFace memilih area terbesar', () {
    final faces = [(w: 10.0, h: 10.0), (w: 30.0, h: 20.0), (w: 20.0, h: 20.0)];

    final largest = largestFace(faces, (f) => f.w * f.h);

    expect(largest, (w: 30.0, h: 20.0));
  });
}
