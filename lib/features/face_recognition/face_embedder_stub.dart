import 'dart:typed_data';

/// Stub untuk Web (Chrome/Edge) karena `tflite_flutter` membutuhkan `dart:ffi`
/// yang tidak tersedia di browser. Aplikasi tetap bisa dikompilasi dan dibuka
/// di Chrome untuk menguji antarmuka & fitur non-kamera.
class FaceEmbedder {
  static const modelAsset = 'assets/models/mobilefacenet.tflite';

  /// Harus sama dengan `face.model_version` di backend. Ganti bila model diganti.
  static const modelVersion = 'mobilefacenet-v1';

  final int inputSize;
  final int embeddingLength;

  const FaceEmbedder._(this.inputSize, this.embeddingLength);

  static Future<FaceEmbedder> load({int threads = 2}) async {
    throw UnsupportedError(
      'Model pengenalan wajah (TFLite) hanya dapat dijalankan di Android/iOS.',
    );
  }

  List<double> embed(Float32List input) {
    throw UnsupportedError(
      'Model pengenalan wajah (TFLite) hanya dapat dijalankan di Android/iOS.',
    );
  }

  void close() {}
}
