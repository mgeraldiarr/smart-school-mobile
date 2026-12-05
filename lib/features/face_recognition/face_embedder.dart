// Gunakan implementasi TFLite asli di platform yang memiliki dart:ffi
// (Android/iOS/Desktop), dan gunakan stub di Web (Chrome/Edge) agar kompilasi
// `flutter run -d chrome` tidak gagal akibat `dart:ffi`.
export 'face_embedder_stub.dart'
    if (dart.library.ffi) 'face_embedder_native.dart';
