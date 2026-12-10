import 'dart:io';
import 'dart:ui' show Size;

import 'package:camera/camera.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';

import '../../face_recognition/face_capture_pipeline.dart';
import 'enrollment_flow.dart';

/// Konversi frame image stream kamera ke [InputImage] ML Kit.
///
/// Kamera harus dibuka dengan `ImageFormatGroup.nv21` (Android) atau
/// `bgra8888` (iOS). Aplikasi dikunci potret, jadi rotasi cukup dari
/// orientasi sensor. Null bila format frame tidak didukung.
InputImage? inputImageFromCameraImage(CameraImage image, CameraDescription camera) {
  final rotation = InputImageRotationValue.fromRawValue(camera.sensorOrientation);
  if (rotation == null) return null;

  final format = InputImageFormatValue.fromRawValue(image.format.raw);
  final supported = Platform.isAndroid
      ? format == InputImageFormat.nv21
      : format == InputImageFormat.bgra8888;
  if (format == null || !supported || image.planes.length != 1) return null;

  final plane = image.planes.first;
  return InputImage.fromBytes(
    bytes: plane.bytes,
    metadata: InputImageMetadata(
      size: Size(image.width.toDouble(), image.height.toDouble()),
      rotation: rotation,
      format: format,
      bytesPerRow: plane.bytesPerRow,
    ),
  );
}

/// Ringkas hasil ML Kit satu frame menjadi [FaceReading] untuk [EnrollmentFlow].
FaceReading faceReadingFrom(List<Face> faces, CameraImage image, CameraDescription camera) {
  if (faces.isEmpty) return const FaceReading(faceCount: 0, faceWidthRatio: 0);

  final face = faces.reduce(
    (a, b) => a.boundingBox.width * a.boundingBox.height >=
            b.boundingBox.width * b.boundingBox.height
        ? a
        : b,
  );
  // Koordinat ML Kit sudah tegak; pada sensor 90°/270° lebar tegak = tinggi frame.
  final sideways = camera.sensorOrientation % 180 != 0;
  final uprightWidth = (sideways ? image.height : image.width).toDouble();

  return FaceReading(
    faceCount: competingFaces([for (final f in faces) f.boundingBox.width]),
    faceWidthRatio: uprightWidth == 0 ? 0 : face.boundingBox.width / uprightWidth,
    yaw: face.headEulerAngleY,
    pitch: face.headEulerAngleX,
  );
}
