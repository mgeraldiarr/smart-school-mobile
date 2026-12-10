import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../../../core/constants/api_constants.dart';
import '../../../core/network/api_service.dart';
import '../models/app_notification.dart';

/// Notifikasi guru/wali dari server. Diperbarui otomatis tanpa ditarik:
/// [sync] dipanggil RealtimeListener saat push FCM masuk dan berkala selama
/// aplikasi dibuka. Tarik-untuk-refresh tetap tersedia.
class NotificationProvider extends ChangeNotifier {
  final ApiService _api;

  NotificationProvider({ApiService? api}) : _api = api ?? ApiService();

  final List<AppNotification> _items = [];
  int _page = 0;
  int _lastPage = 1;
  int _unreadCount = 0;
  bool _isLoading = false;
  bool _isLoadingMore = false;
  bool _isSyncing = false;
  String? _errorMessage;

  List<AppNotification> get items => List.unmodifiable(_items);
  int get unreadCount => _unreadCount;
  bool get hasMore => _page < _lastPage;
  bool get isLoading => _isLoading;
  bool get isLoadingMore => _isLoadingMore;
  bool get hasLoaded => _page > 0;
  String? get errorMessage => _errorMessage;

  Future<void> refresh() async {
    if (_isLoading) return;
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();
    try {
      final page = await _fetch(1);
      _items
        ..clear()
        ..addAll(page);
    } on DioException catch (e) {
      _errorMessage = _messageOf(e) ?? 'Gagal memuat notifikasi. Periksa koneksi ke server.';
    } catch (_) {
      _errorMessage = 'Terjadi kesalahan saat memuat notifikasi.';
    }
    _isLoading = false;
    notifyListeners();
  }

  Future<void> loadMore() async {
    if (_isLoading || _isLoadingMore || !hasMore) return;
    _isLoadingMore = true;
    notifyListeners();
    try {
      final page = await _fetch(_page + 1);
      final known = _items.map((n) => n.id).toSet();
      _items.addAll(page.where((n) => !known.contains(n.id)));
    } on DioException catch (e) {
      _errorMessage = _messageOf(e) ?? 'Gagal memuat notifikasi berikutnya.';
    } catch (_) {
      _errorMessage = 'Gagal memuat notifikasi berikutnya.';
    }
    _isLoadingMore = false;
    notifyListeners();
  }

  Future<void> markRead(AppNotification notification) async {
    if (!notification.isUnread) return;
    notification.readAt = DateTime.now();
    _unreadCount = (_unreadCount - 1).clamp(0, 1 << 30);
    notifyListeners();
    try {
      final response = await _api.post(ApiConstants.notificationRead(notification.id));
      _unreadCount = _countFrom(response) ?? _unreadCount;
    } catch (_) {
      // Dikembalikan agar tampilan sesuai server; dicoba lagi saat diketuk.
      notification.readAt = null;
      _unreadCount++;
    }
    notifyListeners();
  }

  Future<void> markAllRead() async {
    if (_unreadCount == 0) return;
    final unread = _items.where((n) => n.isUnread).toList();
    final previousCount = _unreadCount;
    final now = DateTime.now();
    for (final n in unread) {
      n.readAt = now;
    }
    _unreadCount = 0;
    _errorMessage = null;
    notifyListeners();
    try {
      final response = await _api.post(ApiConstants.notificationsReadAll);
      _unreadCount = _countFrom(response) ?? 0;
    } catch (e) {
      for (final n in unread) {
        n.readAt = null;
      }
      _unreadCount = previousCount;
      _errorMessage = e is DioException
          ? _messageOf(e) ?? 'Gagal menandai notifikasi. Coba lagi.'
          : 'Gagal menandai notifikasi. Coba lagi.';
    }
    notifyListeners();
  }

  /// Tandai dibaca berdasarkan id (dari push yang diketuk). Diabaikan bila
  /// notifikasinya belum ada di daftar.
  Future<void> markReadById(int id) async {
    for (final n in _items) {
      if (n.id == id) return markRead(n);
    }
  }

  /// Hapus satu notifikasi. Langsung hilang dari daftar; dikembalikan bila
  /// server gagal. Mengembalikan false bila gagal ([errorMessage] terisi).
  Future<bool> remove(AppNotification notification) async {
    final index = _items.indexOf(notification);
    if (index < 0) return true;
    _items.removeAt(index);
    if (notification.isUnread) _unreadCount = (_unreadCount - 1).clamp(0, 1 << 30);
    _errorMessage = null;
    notifyListeners();
    try {
      final response = await _api.delete(ApiConstants.notification(notification.id));
      _unreadCount = _countFrom(response) ?? _unreadCount;
      notifyListeners();
      return true;
    } on DioException catch (e) {
      if (e.response?.statusCode == 404) return true; // Sudah terhapus di server.
      _restore(index, notification);
      _errorMessage = _messageOf(e) ?? 'Gagal menghapus notifikasi. Coba lagi.';
    } catch (_) {
      _restore(index, notification);
      _errorMessage = 'Gagal menghapus notifikasi. Coba lagi.';
    }
    notifyListeners();
    return false;
  }

  bool get hasRead => _items.any((n) => !n.isUnread);

  /// Hapus semua yang sudah dibaca (yang belum dibaca tetap ada), lalu muat
  /// ulang halaman 1 agar halaman berikutnya tidak ada yang terlewat.
  Future<bool> removeRead() async {
    _errorMessage = null;
    try {
      await _api.delete(ApiConstants.notifications);
    } on DioException catch (e) {
      _errorMessage = _messageOf(e) ?? 'Gagal menghapus notifikasi. Coba lagi.';
      notifyListeners();
      return false;
    } catch (_) {
      _errorMessage = 'Gagal menghapus notifikasi. Coba lagi.';
      notifyListeners();
      return false;
    }
    _items.removeWhere((n) => !n.isUnread);
    notifyListeners();
    await refresh();
    return true;
  }

  void _restore(int index, AppNotification notification) {
    _items.insert(index.clamp(0, _items.length), notification);
    if (notification.isUnread) _unreadCount++;
  }

  /// Cek diam-diam (tanpa spinner) apakah ada notifikasi baru di halaman 1.
  /// Yang baru disisipkan di atas daftar dan dikembalikan agar pemanggil bisa
  /// menampilkan pemberitahuan dan memuat ulang layar terkait.
  /// Pemanggilan pertama hanya menjadi patokan: tidak ada yang dianggap baru.
  Future<List<AppNotification>> sync() async {
    if (_isLoading || _isSyncing) return const [];
    if (!hasLoaded) {
      await refresh();
      return const [];
    }
    _isSyncing = true;
    try {
      final response = await _api.get(ApiConstants.notifications, queryParameters: {'page': 1});
      final data = response.data['data'] as Map<String, dynamic>;
      final meta = data['meta'] as Map<String, dynamic>;
      final latest = [
        for (final item in data['items'] as List<dynamic>)
          AppNotification.fromJson(item as Map<String, dynamic>),
      ];
      final known = _items.map((n) => n.id).toSet();
      final fresh = latest.where((n) => !known.contains(n.id)).toList();
      final unread = (meta['unread_count'] as num).toInt();
      _lastPage = (meta['last_page'] as num).toInt();
      if (fresh.isEmpty && unread == _unreadCount) return const [];
      _items.insertAll(0, fresh);
      _unreadCount = unread;
      notifyListeners();
      return fresh;
    } catch (_) {
      return const []; // Dicoba lagi pada sync berikutnya; tidak mengganggu layar.
    } finally {
      _isSyncing = false;
    }
  }

  /// Saat keluar akun: notifikasi pengguna sebelumnya tidak boleh terlihat.
  void clear() {
    _items.clear();
    _page = 0;
    _lastPage = 1;
    _unreadCount = 0;
    _errorMessage = null;
    notifyListeners();
  }

  Future<List<AppNotification>> _fetch(int page) async {
    final response = await _api.get(ApiConstants.notifications, queryParameters: {'page': page});
    final data = response.data['data'] as Map<String, dynamic>;
    final meta = data['meta'] as Map<String, dynamic>;
    _page = (meta['current_page'] as num).toInt();
    _lastPage = (meta['last_page'] as num).toInt();
    _unreadCount = (meta['unread_count'] as num).toInt();
    return [
      for (final item in data['items'] as List<dynamic>)
        AppNotification.fromJson(item as Map<String, dynamic>),
    ];
  }

  static int? _countFrom(Response response) {
    final data = (response.data as Map?)?['data'];
    return data is Map && data['unread_count'] is num ? (data['unread_count'] as num).toInt() : null;
  }

  static String? _messageOf(DioException e) {
    final body = e.response?.data;
    if (body is Map && body['message'] is String) return body['message'] as String;
    return null;
  }
}
