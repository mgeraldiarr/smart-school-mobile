import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../../../core/constants/api_constants.dart';
import '../../../core/network/api_service.dart';
import '../models/attendance_meeting.dart';

/// Riwayat pertemuan guru, 20 per halaman, terbaru dulu. [scheduleId] null =
/// semua mata pelajaran.
class AttendanceHistoryController extends ChangeNotifier {
  final ApiService _api;

  AttendanceHistoryController({ApiService? api}) : _api = api ?? ApiService();

  final List<AttendanceMeeting> _items = [];
  int _page = 0;
  int _lastPage = 1;
  int? _scheduleId;
  bool _isLoading = false;
  bool _isLoadingMore = false;
  String? _errorMessage;
  bool _disposed = false;

  List<AttendanceMeeting> get items => List.unmodifiable(_items);
  int? get scheduleId => _scheduleId;
  bool get hasMore => _page < _lastPage;
  bool get isLoading => _isLoading;
  bool get isLoadingMore => _isLoadingMore;
  String? get errorMessage => _errorMessage;

  Future<void> setFilter(int? scheduleId) async {
    _scheduleId = scheduleId;
    await refresh();
  }

  Future<void> refresh() async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();
    try {
      final page = await _fetch(1);
      _items
        ..clear()
        ..addAll(page);
    } on DioException catch (e) {
      _errorMessage = _messageOf(e) ?? 'Gagal memuat riwayat. Periksa koneksi ke server.';
    } catch (_) {
      _errorMessage = 'Terjadi kesalahan saat memuat riwayat.';
    }
    _isLoading = false;
    notifyListeners();
  }

  Future<void> loadMore() async {
    if (_isLoading || _isLoadingMore || !hasMore) return;
    _isLoadingMore = true;
    notifyListeners();
    try {
      _items.addAll(await _fetch(_page + 1));
    } catch (_) {
      _errorMessage = 'Gagal memuat riwayat berikutnya.';
    }
    _isLoadingMore = false;
    notifyListeners();
  }

  Future<List<AttendanceMeeting>> _fetch(int page) async {
    final response = await _api.get(ApiConstants.attendanceHistory, queryParameters: {
      'page': page,
      'schedule_id': ?_scheduleId,
    });
    final data = response.data['data'] as Map<String, dynamic>;
    final meta = data['meta'] as Map<String, dynamic>;
    _page = (meta['current_page'] as num).toInt();
    _lastPage = (meta['last_page'] as num).toInt();
    return [
      for (final item in data['items'] as List<dynamic>)
        AttendanceMeeting.fromJson(item as Map<String, dynamic>),
    ];
  }

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  static String? _messageOf(DioException e) {
    final body = e.response?.data;
    return body is Map && body['message'] is String ? body['message'] as String : null;
  }
}
