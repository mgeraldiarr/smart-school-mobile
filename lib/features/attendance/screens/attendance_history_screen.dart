import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_colors.dart';
import '../../teacher/models/teacher_schedule.dart';
import '../../teacher/providers/teacher_provider.dart';
import '../models/attendance_meeting.dart';
import '../providers/attendance_history_controller.dart';
import 'class_session_screen.dart';

/// Riwayat presensi per pertemuan, terbaru dulu. Ketuk satu pertemuan untuk
/// melihat daftar siswanya. Pertemuan lampau hanya bisa dilihat; hari ini
/// masih bisa dikoreksi (aturan server).
class AttendanceHistoryScreen extends StatefulWidget {
  const AttendanceHistoryScreen({super.key});

  @override
  State<AttendanceHistoryScreen> createState() => _AttendanceHistoryScreenState();
}

class _AttendanceHistoryScreenState extends State<AttendanceHistoryScreen> {
  final _controller = AttendanceHistoryController();
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _controller.refresh();
    _scroll.addListener(() {
      if (_scroll.position.extentAfter < 300) _controller.loadMore();
    });
    // Daftar mapel & kelas untuk saringan.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final teacher = context.read<TeacherProvider>();
      if (teacher.weekSchedules.values.every((l) => l.isEmpty)) teacher.loadWeekSchedules();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _open(AttendanceMeeting meeting) async {
    if (!meeting.canOpen) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Pertemuan ini diajar guru pengganti (${meeting.substituteTeacherName ?? '-'}).'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    await Navigator.of(context).push(ClassSessionScreen.route(meeting.toSchedule(), date: meeting.isoDate));
    if (mounted) _controller.refresh(); // Bisa saja dikoreksi (pertemuan hari ini).
  }

  @override
  Widget build(BuildContext context) {
    final week = context.watch<TeacherProvider>().weekSchedules;
    final options = [
      for (final day in TeacherProvider.schoolDays) ...?week[day],
    ];

    return Scaffold(
      backgroundColor: AppColors.pageBackground,
      appBar: AppBar(
        title: const Text('Riwayat Presensi', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
      ),
      body: ListenableBuilder(
        listenable: _controller,
        builder: (context, _) => RefreshIndicator(
          onRefresh: _controller.refresh,
          child: ListView(
            controller: _scroll,
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
            children: [
              _filter(options),
              const SizedBox(height: 14),
              ..._content(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _filter(List<TeacherSchedule> options) {
    final selected = options.any((s) => s.id == _controller.scheduleId) ? _controller.scheduleId : null;
    return DropdownButtonFormField<int?>(
      initialValue: selected,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: 'Mata pelajaran & kelas',
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
      ),
      items: [
        const DropdownMenuItem<int?>(value: null, child: Text('Semua pelajaran')),
        for (final s in options)
          DropdownMenuItem<int?>(
            value: s.id,
            child: Text('${s.subjectName} • ${s.className} • ${s.dayOfWeek} ${s.startTime.replaceAll(':', '.')}',
                overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: _controller.setFilter,
    );
  }

  List<Widget> _content() {
    final items = _controller.items;
    if (_controller.isLoading && items.isEmpty) {
      return const [Padding(padding: EdgeInsets.all(48), child: Center(child: CircularProgressIndicator()))];
    }
    if (items.isEmpty) {
      final error = _controller.errorMessage;
      return [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 48),
          child: Column(
            children: [
              Icon(error != null ? Icons.cloud_off_outlined : Icons.history, size: 44, color: AppColors.textFaint),
              const SizedBox(height: 12),
              Text(
                error ?? 'Belum ada pertemuan yang tercatat.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.textMuted),
              ),
              if (error != null) ...[
                const SizedBox(height: 12),
                FilledButton(onPressed: _controller.refresh, child: const Text('Coba lagi')),
              ],
            ],
          ),
        ),
      ];
    }

    final widgets = <Widget>[];
    String? group;
    for (final m in items) {
      final label = DateFormat('EEEE, d MMMM yyyy', 'id_ID').format(m.date);
      if (label != group) {
        widgets.add(Padding(
          padding: EdgeInsets.only(top: group == null ? 0 : 10, bottom: 8),
          child: Text(label,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.textMuted)),
        ));
        group = label;
      }
      widgets.add(_MeetingCard(meeting: m, onTap: () => _open(m)));
    }
    if (_controller.isLoadingMore) {
      widgets.add(const Padding(
        padding: EdgeInsets.all(12),
        child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
      ));
    }
    return widgets;
  }
}

class _MeetingCard extends StatelessWidget {
  final AttendanceMeeting meeting;
  final VoidCallback onTap;

  const _MeetingCard({required this.meeting, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final note = meeting.isSubstitute
        ? 'Anda menggantikan ${meeting.originalTeacherName ?? '-'}'
        : meeting.canOpen
            ? null
            : 'Diajar guru pengganti: ${meeting.substituteTeacherName ?? '-'}';

    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: AppColors.border),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${meeting.subjectName} • Kelas ${meeting.className}',
                        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                    const SizedBox(height: 2),
                    Text(
                      '${meeting.startTime.replaceAll(':', '.')} - ${meeting.endTime.replaceAll(':', '.')}'
                      ' • ${meeting.summaryText}',
                      style: TextStyle(fontSize: 11.5, color: AppColors.textMuted),
                    ),
                    if (note != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(note,
                            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.warningText)),
                      ),
                  ],
                ),
              ),
              Text(
                '${meeting.summary.hadir}/${meeting.summary.total}',
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.successText),
              ),
              Icon(meeting.canOpen ? Icons.chevron_right : Icons.lock_outline, color: AppColors.textFaint),
            ],
          ),
        ),
      ),
    );
  }
}
