import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../../../core/constants/api_constants.dart';
import '../../../core/network/api_service.dart';
import '../models/question.dart';

/// Tanya Guru untuk guru dan wali: daftar percakapan dan satu percakapan yang
/// sedang dibuka. Diperbarui otomatis oleh RealtimeListener.
class QuestionProvider extends ChangeNotifier {
  final ApiService _api;

  QuestionProvider({ApiService? api}) : _api = api ?? ApiService();

  List<Question> _items = const [];
  Question? _thread;
  int? _openId;
  Object? _openOwner;
  bool _isLoading = false;
  bool _hasLoaded = false;
  bool _isSending = false;
  String? _listError;
  String? _threadError;
  String? _actionError;

  List<Question> get items => _items;

  /// Percakapan yang sedang dibuka; null selama dimuat pertama kali.
  Question? get thread => _thread;
  int? get openId => _openId;
  bool get isLoading => _isLoading;
  bool get hasLoaded => _hasLoaded;
  bool get isSending => _isSending;
  String? get listError => _listError;
  String? get threadError => _threadError;

  /// Pesan error dari kirim/tutup terakhir yang gagal.
  String? get actionError => _actionError;

  /// Jumlah percakapan yang punya pesan belum dibaca.
  int get unreadCount => _items.where((q) => q.unreadCount > 0).length;
  int get waitingCount => _items.where((q) => q.status == QuestionStatus.waiting).length;

  Future<void> refresh() async {
    if (_isLoading) return;
    _isLoading = true;
    _listError = null;
    notifyListeners();
    try {
      final r = await _api.get(ApiConstants.questions);
      _items = [
        for (final q in _data(r)['items'] as List<dynamic>) Question.fromJson(q as Map<String, dynamic>),
      ];
      _hasLoaded = true;
    } catch (e) {
      _listError = _messageOf(e) ?? 'Gagal memuat pertanyaan. Periksa koneksi ke server.';
    }
    _isLoading = false;
    notifyListeners();
  }

  /// Layar percakapan dibuka. Server menandai pesannya sudah dibaca.
  ///
  /// [owner] adalah layarnya: saat notifikasi membuka ulang percakapan yang
  /// sama, layar lama yang tertutup belakangan tidak boleh menutup yang baru.
  Future<void> openThread(int id, {required Object owner}) async {
    _openOwner = owner;
    if (_openId != id) _thread = null;
    _openId = id;
    _threadError = null;
    notifyListeners();
    await _loadThread(id);
  }

  /// Layar percakapan ditutup. Diabaikan bila percakapan lain sudah dibuka.
  void leaveThread(Object owner) {
    if (!identical(_openOwner, owner)) return;
    _openOwner = null;
    _openId = null;
    _thread = null;
  }

  /// Ada pesan baru dari server: perbarui daftar dan percakapan yang terbuka.
  Future<void> onNewMessage() async {
    final id = _openId;
    if (id != null) await _loadThread(id);
    await refresh();
  }

  Future<void> _loadThread(int id) async {
    try {
      final r = await _api.get(ApiConstants.question(id));
      if (_openId != id) return; // Sudah pindah layar saat menunggu.
      _setThread(Question.fromJson(_data(r)));
      _threadError = null;
    } catch (e) {
      if (_openId != id) return;
      _threadError = _messageOf(e) ?? 'Gagal memuat percakapan. Periksa koneksi ke server.';
    }
    notifyListeners();
  }

  /// Guru dan topik untuk anak ini. Null bila gagal ([actionError] terisi).
  Future<AskOptions?> loadAskOptions(int studentId) async {
    _actionError = null;
    try {
      final r = await _api.get(ApiConstants.parentTeachers, queryParameters: {'student_id': studentId});
      return AskOptions.fromJson(_data(r));
    } catch (e) {
      _actionError = _messageOf(e) ?? 'Gagal memuat daftar guru. Periksa koneksi ke server.';
      return null;
    }
  }

  /// Kirim pertanyaan baru. Mengembalikan percakapannya, atau null bila gagal.
  Future<Question?> ask({
    required int studentId,
    required int teacherId,
    required String topic,
    required String message,
  }) => _send(
    () => _api.post(ApiConstants.questions, data: {
      'student_id': studentId,
      'teacher_id': teacherId,
      'topic': topic,
      'message': message.trim(),
    }),
  );

  Future<bool> reply(int id, String message) async =>
      await _send(() => _api.post(ApiConstants.questionMessages(id), data: {'message': message.trim()})) != null;

  Future<bool> close(int id) async => await _send(() => _api.post(ApiConstants.questionClose(id))) != null;

  /// Satu pengiriman pada satu waktu, supaya ketukan ganda tidak terkirim dua kali.
  Future<Question?> _send(Future<Response> Function() request) async {
    if (_isSending) return null;
    _isSending = true;
    _actionError = null;
    notifyListeners();
    Question? result;
    try {
      result = Question.fromJson(_data(await request()));
      _setThread(result);
    } catch (e) {
      _actionError = _messageOf(e) ?? 'Gagal mengirim. Periksa koneksi lalu coba lagi.';
    }
    _isSending = false;
    notifyListeners();
    return result;
  }

  /// Simpan versi terbaru, dan samakan barisnya di daftar.
  void _setThread(Question question) {
    if (_openId == question.id) _thread = question;
    _items = [
      for (final q in _items)
        if (q.id != question.id) q else question,
      if (_items.every((q) => q.id != question.id)) question,
    ]..sort(_order);
  }

  /// Sama dengan urutan server: yang belum selesai di atas, lalu terbaru dulu.
  static int _order(Question a, Question b) {
    if (a.isClosed != b.isClosed) return a.isClosed ? 1 : -1;
    final byTime = b.lastMessageAt.compareTo(a.lastMessageAt);
    return byTime != 0 ? byTime : b.id.compareTo(a.id);
  }

  /// Saat keluar akun: percakapan pengguna sebelumnya tidak boleh terlihat.
  void clear() {
    _items = const [];
    _thread = null;
    _openId = null;
    _hasLoaded = false;
    _listError = null;
    _threadError = null;
    _actionError = null;
    notifyListeners();
  }

  static Map<String, dynamic> _data(Response r) => (r.data as Map)['data'] as Map<String, dynamic>;

  static String? _messageOf(Object e) {
    final body = e is DioException ? e.response?.data : null;
    return body is Map && body['message'] is String ? body['message'] as String : null;
  }
}
