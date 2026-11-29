import 'package:flutter/material.dart';

import '../../teacher/models/teacher_schedule.dart';
import '../models/attendance_session.dart';
import '../providers/attendance_session_controller.dart';
import 'manual_attendance_screen.dart';

/// Rekap kehadiran siswa untuk satu jadwal hari ini (data dari server).
class AttendanceListScreen extends StatefulWidget {
  final TeacherSchedule schedule;

  const AttendanceListScreen({super.key, required this.schedule});

  @override
  State<AttendanceListScreen> createState() => _AttendanceListScreenState();
}

class _AttendanceListScreenState extends State<AttendanceListScreen> {
  late final _controller = AttendanceSessionController(scheduleId: widget.schedule.id)..load();
  String _search = '';

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _openManual() async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => ManualAttendanceScreen(schedule: widget.schedule)),
    );
    if (mounted) _controller.load();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        final session = _controller.session;
        final query = _search.toLowerCase();
        final students = [
          for (final s in session?.students ?? const <StudentAttendance>[])
            if (s.name.toLowerCase().contains(query) || s.nis.contains(query)) s,
        ];

        return Scaffold(
          backgroundColor: const Color(0xFFF5F8FD),
          appBar: AppBar(
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Daftar Kehadiran', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                Text(
                  '${widget.schedule.subjectName} • Kelas ${widget.schedule.className} • ${widget.schedule.timeRange}',
                  style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                ),
              ],
            ),
          ),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: _openManual,
            icon: const Icon(Icons.edit_note),
            label: const Text('Presensi manual'),
          ),
          body: RefreshIndicator(
            onRefresh: _controller.load,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 96),
              children: [
                if (_controller.isLoading && session == null)
                  const Padding(padding: EdgeInsets.all(48), child: Center(child: CircularProgressIndicator()))
                else if (session == null)
                  _ErrorBox(message: _controller.errorMessage ?? 'Gagal memuat presensi.', onRetry: _controller.load)
                else ...[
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
                  const SizedBox(height: 12),
                  if (students.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(32),
                      child: Text(
                        session.students.isEmpty ? 'Belum ada siswa aktif di kelas ini.' : 'Siswa tidak ditemukan.',
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.grey),
                      ),
                    )
                  else
                    for (final (i, s) in students.indexed) _StudentTile(number: i + 1, student: s),
                ],
              ],
            ),
          ),
        );
      },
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

class _StudentTile extends StatelessWidget {
  final int number;
  final StudentAttendance student;

  const _StudentTile({required this.number, required this.student});

  @override
  Widget build(BuildContext context) {
    final detail = [
      'NIS ${student.nis}',
      if (student.checkInTime != null) 'masuk ${student.checkInTime}',
      if (student.byFaceScan) 'pindai wajah',
    ].join(' • ');

    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 8),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: Colors.grey.shade200),
      ),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: const Color(0xFFE3F2FD),
          child: Text('$number', style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF1976D2))),
        ),
        title: Text(student.name, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
        subtitle: Text(detail, style: const TextStyle(fontSize: 11)),
        trailing: StatusBadge(status: student.status),
      ),
    );
  }
}

/// Label status berwarna, dipakai di daftar kehadiran & presensi manual.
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
