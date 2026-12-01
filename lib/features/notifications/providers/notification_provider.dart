import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../../../core/constants/api_constants.dart';
import '../../../core/network/api_service.dart';
import '../models/app_notification.dart';

/// Notifikasi guru/wali dari server. Belum ada push (FCM): daftar diambil saat
/// layar dibuka, saat ditarik refresh, dan saat dashboard tampil (badge).
class NotificationProvider extends ChangeNotifier {
  final ApiService _api;

  NotificationProvider({ApiService? api}) : _api = api ?? ApiService();

  final List<AppNotification> _items = [];
  int _page = 0;
  int _lastPage = 1;
  int _unreadCount = 0;
  bool _isLoading = false;
  bool _isLoadingMore = false;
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
