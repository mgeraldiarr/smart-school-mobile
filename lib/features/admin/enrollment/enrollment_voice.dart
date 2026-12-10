import 'package:flutter_tts/flutter_tts.dart';

/// Menentukan kapan sebuah kalimat layak diucapkan. Murni Dart supaya bisa dites.
///
/// Siswa tidak melihat layar (kamera belakang menghadap mereka), jadi instruksi
/// harus terdengar. Instruksi baru diucapkan langsung; petunjuk diberi jeda
/// supaya suara tidak menumpuk saat pembacaan wajah berubah tiap frame.
class VoicePrompter {
  static const hintGap = Duration(seconds: 3);
  static const repeatGap = Duration(seconds: 7);

  final void Function(String text) speak;
  final DateTime Function() now;

  VoicePrompter({required this.speak, this.now = DateTime.now});

  String? _instruction;
  String? _lastSpoken;
  DateTime? _lastSpokenAt;

  void update(String instruction, String? hint) {
    if (instruction != _instruction) {
      _instruction = instruction;
      _say(instruction);
      return;
    }
    if (hint == null) return;

    final quiet = now().difference(_lastSpokenAt!);
    if (quiet >= (hint == _lastSpoken ? repeatGap : hintGap)) _say(hint);
  }

  void _say(String text) {
    _lastSpoken = text;
    _lastSpokenAt = now();
    speak(text);
  }
}

/// Suara dari mesin text-to-speech bawaan HP. Suara hanya alat bantu: kalau
/// mesinnya tidak ada, pendaftaran tetap berjalan dengan teks di layar.
class EnrollmentVoice {
  final FlutterTts _tts = FlutterTts();
  late final Future<void> _ready = _quietly(() => _tts.setLanguage('id-ID'));

  Future<void> say(String text) async {
    await _ready;
    await _quietly(() async {
      await _tts.stop(); // Kalimat terbaru menggantikan yang masih diucapkan.
      await _tts.speak(text);
    });
  }

  Future<void> stop() => _quietly(_tts.stop);

  static Future<void> _quietly(Future<dynamic> Function() action) async {
    try {
      await action();
    } catch (_) {
      // Tanpa suara pun alur tetap bisa diselesaikan.
    }
  }
}
