import 'dart:typed_data';

import 'package:camera/camera.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:image/image.dart' as img;

import 'face_embedder.dart';
import 'face_preprocessor.dart';

/// Pipeline foto → embedding yang dipakai bersama oleh prototipe, pendaftaran
/// wajah admin, dan (nanti) scan guru. Semuanya HARUS lewat sini: kalau cara
/// potong atau ukurannya berbeda, batas cocok 0,75 tidak berlaku lagi.

enum CaptureFailure { noFace, multipleFaces, unreadable }

class FaceCapture {
  final List<double> embedding;

  /// Input model 112×112 (untuk uji kecepatan di prototipe).
  final Float32List input;
  final Uint8List cropPng;
  final Face face;
  final int faceCount;
  final int detectMs, prepareMs, modelMs;

  const FaceCapture({
    required this.embedding,
    required this.input,
    required this.cropPng,
    required this.face,
    required this.faceCount,
    required this.detectMs,
    required this.prepareMs,
    required this.modelMs,
  });
}

class CaptureResult {
  final FaceCapture? capture;
  final CaptureFailure? failure;

  const CaptureResult.success(FaceCapture this.capture) : failure = null;
  const CaptureResult.failed(CaptureFailure this.failure) : capture = null;
}

/// Null bila jumlah wajah bisa dipakai.
CaptureFailure? checkFaceCount(int count, {required bool requireSingleFace}) {
  if (count == 0) return CaptureFailure.noFace;
  if (requireSingleFace && count > 1) return CaptureFailure.multipleFaces;
  return null;
}

/// Jumlah wajah yang bisa tertukar dengan wajah utama. Orang di latar belakang
/// (lebarnya kurang dari separuh wajah terbesar) tidak dihitung.
int competingFaces(List<double> widths) {
  if (widths.isEmpty) return 0;
  final largest = widths.reduce((a, b) => a >= b ? a : b);
  return widths.where((w) => w >= largest / 2).length;
}

/// Wajah terbesar = orang yang paling dekat ke kamera.
T largestFace<T>(List<T> faces, double Function(T) area) =>
    faces.reduce((a, b) => area(a) >= area(b) ? a : b);

class FaceCapturePipeline {
  final FaceEmbedder embedder;
  final FaceDetector detector;
  final FacePreprocessor _preprocessor;

  FaceCapturePipeline({required this.embedder, required this.detector})
    : _preprocessor = FacePreprocessor(inputSize: embedder.inputSize);

  /// Pendaftaran memakai `requireSingleFace: true` supaya wajah orang lain yang
  /// sama dekatnya tidak ikut tersimpan.
  Future<CaptureResult> fromPhoto(
    XFile photo, {
    bool requireSingleFace = true,
  }) async {
    final detectWatch = Stopwatch()..start();
    final faces = await detector.processImage(InputImage.fromFilePath(photo.path));
    detectWatch.stop();

    final failure = checkFaceCount(
      competingFaces([for (final f in faces) f.boundingBox.width]),
      requireSingleFace: requireSingleFace,
    );
    if (failure != null) return CaptureResult.failed(failure);
    final face = largestFace(
      faces,
      (f) => f.boundingBox.width * f.boundingBox.height,
    );

    final prepareWatch = Stopwatch()..start();
    final decoded = img.decodeImage(await photo.readAsBytes());
    if (decoded == null) return const CaptureResult.failed(CaptureFailure.unreadable);
    // Putar sesuai EXIF agar sejajar dengan koordinat dari ML Kit.
    final upright = img.bakeOrientation(decoded);
    final box = face.boundingBox;
    final crop = _preprocessor.cropFace(
      upright,
      FaceBox(box.left, box.top, box.width, box.height),
    );
    final input = _preprocessor.toInput(crop);
    prepareWatch.stop();

    final modelWatch = Stopwatch()..start();
    final embedding = embedder.embed(input);
    modelWatch.stop();

    return CaptureResult.success(
      FaceCapture(
        embedding: embedding,
        input: input,
        cropPng: img.encodePng(crop),
        face: face,
        faceCount: faces.length,
        detectMs: detectWatch.elapsedMilliseconds,
        prepareMs: prepareWatch.elapsedMilliseconds,
        modelMs: modelWatch.elapsedMilliseconds,
      ),
    );
  }
}
