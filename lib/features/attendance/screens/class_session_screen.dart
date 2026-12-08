import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/network/api_service.dart';
import '../../teacher/models/teacher_schedule.dart';
import '../../teacher/providers/teacher_provider.dart';
import '../models/attendance_session.dart';
import '../providers/attendance_session_controller.dart';
import 'face_scan_screen.dart';

/// Pusat presensi satu pelajaran: ringkasan, daftar siswa, scan wajah, dan
/// ubah status manual. Semua jalan masuk (dashboard, konfirmasi mengajar,
/// layar sukses scan) kembali ke layar ini.
///
/// Aturan dari server: scan hanya selama jam pelajaran, koreksi manual sampai
/// akhir hari, tanggal lampau hanya dilihat.
class ClassSessionScreen extends StatefulWidget {
  static const routeName = 'sesi-kelas';

  final TeacherSchedule schedule;

  /// "YYYY-MM-DD" untuk membuka pertemuan lampau dari Riwayat; null = hari ini.
  final String? date;
  final ApiService? api;

  const ClassSessionScreen({
    super.key,
    required this.schedule,
    this.date,
    this.api,
  });

  static Route<void> route(TeacherSchedule schedule, {String? date}) => MaterialPageRoute(
    settings: const RouteSettings(name: routeName),
    builder: (_) => ClassSessionScreen(schedule: schedule, date: date),
  );

  @override
  State<ClassSessionScreen> createState() => _ClassSessionScreenState();
}

enum _Filter { all, notYet, done }

class _ClassSessionScreenState extends State<ClassSessionScreen> {
  late final _controller = AttendanceSessionController(
    scheduleId: widget.schedule.id,
    date: widget.date,
    api: widget.api,
  )..load();
  String _search = '';
  _Filter _filter = _Filter.all;
  bool _cancelling = false;

  TeacherSchedule get schedule => widget.schedule;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _snack(String text, {Color? color}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(text), backgroundColor: color, behavior: SnackBarBehavior.floating),
    );
  }

  Future<void> _openScanner() async {
    if (_controller.pendingCount > 0) {
      _snack('Simpan dulu ${_controller.pendingCount} perubahan sebelum scan wajah.');
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => FaceScanScreen(schedule: schedule)),
    );
    if (mounted) _controller.load();
  }

  Future<void> _save() async {
    final total = _controller.pendingCount;
    final saved = await _controller.savePending();
    if (!mounted) return;
    final error = _controller.errorMessage;
    _snack(
      error == null ? 'Presensi $saved siswa tersimpan.' : '$saved dari $total tersimpan. $error',
      color: error == null ? const Color(0xFF2E7D32) : const Color(0xFFC62828),
    );
  }

  Future<void> _cancelStart() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text(
          'Batalkan Mulai Mengajar?',
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w700,
            color: AppColors.textDark,
          ),
        ),
        content: Text(
          'Catatan mulai mengajar pada ${schedule.subjectName} '
              '(Kelas ${schedule.className}) akan dibatalkan.',
          style: const TextStyle(
            fontSize: 13,
            color: AppColors.textMuted,
            height: 1.45,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text(
              'Tidak',
              style: TextStyle(color: AppColors.textMuted),
            ),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.dangerRed,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            child: const Text('Ya, Batalkan'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _cancelling = true);
    final result = await context.read<TeacherProvider>().cancelStartTeaching(schedule.id);
    if (!mounted) return;
    setState(() => _cancelling = false);

    if (!result.ok) {
      _snack(result.message, color: const Color(0xFFC62828));
      await _controller.load();
      return;
    }

    _snack(result.message);
    Navigator.of(context).pop();
  }

  Future<bool> _confirmLeave() async {
    if (_controller.pendingCount == 0) return true;
    final leave = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Perubahan belum disimpan'),
        content: Text('${_controller.pendingCount} perubahan presensi akan hilang.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Tetap di sini')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Buang')),
        ],
      ),
    );
    return leave ?? false;
  }

  /// Penjelasan aturan saat ini, supaya guru tahu kenapa tombol mati.
  (String, IconData, Color) _rules(AttendanceSession session) {
    if (session.cancellation case final c?) {
      return ('Pelajaran ini ditiadakan (${c.label}). Tidak ada presensi.', Icons.event_busy_outlined, const Color(0xFFB45309));
    }
    if (session.scanOpen) {
      return (
        'Pelajaran sedang berlangsung. Scan wajah siswa, atau ketuk status untuk mengubah manual.',
        Icons.play_circle_outline,
        const Color(0xFF1565C0),
      );
    }
    if (session.manualOpen) {
      final before = schedule.statusAt(DateTime.now()) == ScheduleStatus.upcoming;
      return (
        before
            ? 'Pelajaran belum dimulai. Scan wajah dibuka pukul ${schedule.startTime.replaceAll(':', '.')}.'
            : 'Pelajaran sudah selesai, jadi scan wajah ditutup. Koreksi manual masih bisa sampai akhir hari ini.',
        Icons.schedule,
        const Color(0xFFB45309),
      );
    }
    return ('Presensi tanggal ini hanya bisa dilihat.', Icons.lock_outline, const Color(0xFF64748B));
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        final session = _controller.session;
        final all = session?.students ?? const <StudentAttendance>[];
        bool notYet(StudentAttendance s) => _controller.statusOf(s.studentId) == AttendanceStatus.belumAbsen;
        final query = _search.toLowerCase();
        final students = [
          for (final s in all)
            if ((s.name.toLowerCase().contains(query) || s.nis.contains(query)) &&
                switch (_filter) {
                  _Filter.all => true,
                  _Filter.notYet => notYet(s),
                  _Filter.done => !notYet(s),
                })
              s,
        ];
        final notYetCount = all.where(notYet).length;

        return PopScope(
          canPop: _controller.pendingCount == 0,
          onPopInvokedWithResult: (didPop, _) async {
            if (didPop) return;
            if (await _confirmLeave() && context.mounted) Navigator.of(context).pop();
          },
          child: Scaffold(
            backgroundColor: const Color(0xFFF5F8FD),
            appBar: AppBar(
              title: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Sesi Kelas', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                  Text(
                    [
                      if (widget.date != null) DateFormat('EEE, d MMM yyyy', 'id_ID').format(DateTime.parse(widget.date!)),
                      schedule.subjectName,
                      'Kelas ${schedule.className}',
                      schedule.timeRange,
                    ].join(' • '),
                    style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                  ),
                ],
              ),
            ),
            bottomNavigationBar: session == null ? null : _bottomBar(session),
            body: RefreshIndicator(
              onRefresh: _controller.load,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                children: [
                  if (_controller.isLoading && session == null)
                    const Padding(padding: EdgeInsets.all(48), child: Center(child: CircularProgressIndicator()))
                  else if (session == null)
                    _ErrorBox(message: _controller.errorMessage ?? 'Gagal memuat presensi.', onRetry: _controller.load)
                  else ...[
                    _banner(_rules(session)),
                    if (session.scanOpen && session.notEnrolledCount > 0) ...[
                      const SizedBox(height: 8),
                      _banner((
                        '${session.notEnrolledCount} siswa belum didaftarkan wajahnya (bertanda di daftar). '
                            'Absen mereka secara manual.',
                        Icons.face_retouching_off,
                        const Color(0xFFB45309),
                      )),
                    ],
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        for (final status in [
                          AttendanceStatus.hadir,
                          AttendanceStatus.sakit,
                          AttendanceStatus.izin,
                          AttendanceStatus.alpa,
                          AttendanceStatus.belumAbsen,
                        ])
                          Expanded(child: _CountBox(status: status, count: session.countOf(status))),
                      ],
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      onChanged: (v) => setState(() => _search = v),
                      decoration: InputDecoration(
                        hintText: 'Cari nama atau NIS siswa',
                        prefixIcon: const Icon(Icons.search),
                        filled: true,
                        fillColor: Colors.white,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final (filter, label) in [
                          (_Filter.all, 'Semua ${all.length}'),
                          (_Filter.notYet, 'Belum Absen $notYetCount'),
                          (_Filter.done, 'Sudah Absen ${all.length - notYetCount}'),
                        ])
                          ChoiceChip(
                            label: Text(label),
                            selected: _filter == filter,
                            onSelected: (_) => setState(() => _filter = filter),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    if (students.isEmpty)
                      Padding(
                        padding: const EdgeInsets.all(32),
                        child: Text(
                          all.isEmpty ? 'Belum ada siswa aktif di kelas ini.' : 'Siswa tidak ditemukan.',
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Colors.grey),
                        ),
                      )
                    else
                      for (final s in students) _row(s, session),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget? _bottomBar(AttendanceSession session) {
    final pending = _controller.pendingCount;
    if (pending > 0) {
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton.icon(
            onPressed: _controller.isSaving ? null : _save,
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
            icon: _controller.isSaving
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.check),
            label: Text('Simpan $pending perubahan'),
          ),
        ),
      );
    }
    if (!session.manualOpen) return null;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            FilledButton.icon(
              onPressed: session.scanOpen && !_cancelling ? _openScanner : null,
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
              icon: const Icon(Icons.face_retouching_natural),
              label: Text(
                session.scanOpen
                    ? 'Scan Wajah Siswa'
                    : 'Scan wajah hanya saat jam pelajaran',
              ),
            ),
            if (session.canCancelStart) ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: _cancelling ? null : _cancelStart,
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(44),
                  foregroundColor: AppColors.dangerRed,
                  side: BorderSide(
                    color: AppColors.dangerRed.withValues(alpha: 0.4),
                  ),
                ),
                icon: _cancelling
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.undo_rounded, size: 18),
                label: const Text('Batalkan mulai mengajar'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _banner((String, IconData, Color) info) {
    final (text, icon, color) = info;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(12)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: TextStyle(fontSize: 12, color: color, height: 1.4))),
        ],
      ),
    );
  }

  Widget _row(StudentAttendance s, AttendanceSession session) {
    final current = _controller.statusOf(s.studentId);
    final changed = _controller.isPending(s.studentId);
    final detail = [
      'NIS ${s.nis}',
      if (changed) 'belum disimpan' else ?s.note,
    ].join(' • ');

    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 8),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: changed ? const Color(0xFF1565C0) : Colors.grey.shade200),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(s.name, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                      Text(
                        detail,
                        style: TextStyle(fontSize: 11, color: changed ? const Color(0xFF1565C0) : Colors.grey.shade600),
                      ),
                    ],
                  ),
                ),
                if (!s.faceEnrolled)
                  const Tooltip(
                    message: 'Wajah belum didaftarkan admin. Absen manual.',
                    child: Padding(
                      padding: EdgeInsets.only(left: 6),
                      child: Icon(Icons.face_retouching_off, size: 18, color: Color(0xFFB45309)),
                    ),
                  ),
                if (!session.manualOpen) ...[
                  const SizedBox(width: 8),
                  StatusBadge(status: current),
                ],
              ],
            ),
            if (session.manualOpen) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                children: [
                  for (final status in AttendanceStatus.choosable)
                    ChoiceChip(
                      label: Text(status.label),
                      selected: current == status,
                      selectedColor: status.color.withValues(alpha: 0.18),
                      labelStyle: TextStyle(
                        fontSize: 12,
                        color: current == status ? status.color : null,
                        fontWeight: current == status ? FontWeight.bold : null,
                      ),
                      onSelected: _controller.isSaving ? null : (_) => _controller.setStatus(s.studentId, status),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _CountBox extends StatelessWidget {
  final AttendanceStatus status;
  final int count;

  const _CountBox({required this.status, required this.count});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 3),
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        color: status.color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Text('$count', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: status.color)),
          Text(
            status == AttendanceStatus.belumAbsen ? 'Belum' : status.label,
            style: TextStyle(fontSize: 10, color: status.color),
          ),
        ],
      ),
    );
  }
}

/// Label status berwarna.
class StatusBadge extends StatelessWidget {
  final AttendanceStatus status;

  const StatusBadge({super.key, required this.status});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: status.color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(status.label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: status.color)),
    );
  }
}

class _ErrorBox extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;

  const _ErrorBox({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 48),
      child: Column(
        children: [
          Icon(Icons.cloud_off_outlined, size: 48, color: Colors.grey.shade400),
          const SizedBox(height: 12),
          Text(message, textAlign: TextAlign.center, style: TextStyle(color: Colors.grey.shade600)),
          const SizedBox(height: 16),
          FilledButton(onPressed: onRetry, child: const Text('Coba lagi')),
        ],
      ),
    );
  }
}
