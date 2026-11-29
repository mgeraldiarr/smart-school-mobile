import 'package:flutter/material.dart';

import '../../teacher/models/teacher_schedule.dart';
import '../models/attendance_session.dart';
import '../providers/attendance_session_controller.dart';

/// Presensi manual: guru memilih Hadir/Sakit/Izin/Alpa per siswa, lalu
/// menyimpan. Dipakai bila pindai wajah tidak bisa, dan untuk koreksi sampai
/// akhir hari (aturan server).
class ManualAttendanceScreen extends StatefulWidget {
  final TeacherSchedule schedule;

  const ManualAttendanceScreen({super.key, required this.schedule});

  @override
  State<ManualAttendanceScreen> createState() => _ManualAttendanceScreenState();
}

enum _Filter { all, notYet, done }

class _ManualAttendanceScreenState extends State<ManualAttendanceScreen> {
  late final _controller = AttendanceSessionController(scheduleId: widget.schedule.id)..load();
  String _search = '';
  _Filter _filter = _Filter.all;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final total = _controller.pendingCount;
    final saved = await _controller.savePending();
    if (!mounted) return;
    final error = _controller.errorMessage;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          error == null ? 'Presensi $saved siswa tersimpan.' : '$saved dari $total tersimpan. $error',
        ),
        backgroundColor: error == null ? const Color(0xFF2E7D32) : const Color(0xFFC62828),
      ),
    );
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
                  const Text('Absensi Manual', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                  Text(
                    '${widget.schedule.subjectName} • Kelas ${widget.schedule.className} • ${widget.schedule.timeRange}',
                    style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                  ),
                ],
              ),
            ),
            bottomNavigationBar: SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: FilledButton.icon(
                  onPressed: _controller.pendingCount == 0 || _controller.isSaving ? null : _save,
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                  icon: _controller.isSaving
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.check),
                  label: Text('Simpan ${_controller.pendingCount} perubahan'),
                ),
              ),
            ),
            body: RefreshIndicator(
              onRefresh: _controller.load,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                children: [
                  if (_controller.isLoading && session == null)
                    const Padding(padding: EdgeInsets.all(48), child: Center(child: CircularProgressIndicator()))
                  else if (session == null)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 48),
                      child: Column(
                        children: [
                          Text(
                            _controller.errorMessage ?? 'Gagal memuat presensi.',
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 16),
                          FilledButton(onPressed: _controller.load, child: const Text('Coba lagi')),
                        ],
                      ),
                    )
                  else ...[
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEBF3FA),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Text(
                        'Pilih status tiap siswa, lalu tekan Simpan. Koreksi bisa dilakukan sampai akhir hari ini.',
                        style: TextStyle(fontSize: 12, color: Color(0xFF1565C0)),
                      ),
                    ),
                    const SizedBox(height: 12),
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
                      const Padding(
                        padding: EdgeInsets.all(32),
                        child: Text('Siswa tidak ditemukan.', textAlign: TextAlign.center),
                      )
                    else
                      for (final s in students) _buildRow(s),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildRow(StudentAttendance s) {
    final current = _controller.statusOf(s.studentId);
    final changed = _controller.isPending(s.studentId);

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
            Text(s.name, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
            Text(
              'NIS ${s.nis}${changed ? ' • belum disimpan' : ''}',
              style: TextStyle(fontSize: 11, color: changed ? const Color(0xFF1565C0) : Colors.grey),
            ),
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
        ),
      ),
    );
  }
}
