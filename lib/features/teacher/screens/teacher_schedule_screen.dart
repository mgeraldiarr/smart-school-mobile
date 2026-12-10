import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_colors.dart';
import '../../attendance/screens/attendance_history_screen.dart';
import '../models/teacher_schedule.dart';
import '../providers/teacher_provider.dart';

/// Jadwal mengajar mingguan guru. Datanya dari server (diatur admin di web),
/// dimuat saat tab dibuka, saat aplikasi kembali dibuka, dan saat ditarik.
class TeacherScheduleScreen extends StatefulWidget {
  const TeacherScheduleScreen({super.key});

  @override
  State<TeacherScheduleScreen> createState() => _TeacherScheduleScreenState();
}

class _TeacherScheduleScreenState extends State<TeacherScheduleScreen>
    with WidgetsBindingObserver {
  static const _shortDays = ['Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab'];

  late int _selectedDayIndex = TeacherProvider.schoolDayIndex(DateTime.now());

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _refresh());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // Perubahan jadwal dari admin ikut terlihat saat guru membuka aplikasi lagi.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _refresh() => context.read<TeacherProvider>().loadWeekSchedules();

  @override
  Widget build(BuildContext context) {
    final teacher = context.watch<TeacherProvider>();
    final now = DateTime.now();
    final dates = TeacherProvider.weekDates(now);
    final todayIndex = now.weekday == DateTime.sunday ? -1 : now.weekday - 1;
    final day = TeacherProvider.schoolDays[_selectedDayIndex];
    final lessons = teacher.weekSchedules[day] ?? const <TeacherSchedule>[];
    final totalPerWeek = teacher.weekSchedules.values.fold<int>(0, (n, l) => n + l.length);

    return Scaffold(
      backgroundColor: AppColors.pageBackground,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(bottom: BorderSide(color: AppColors.border)),
            ),
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Jadwal Mengajar',
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textDark,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${DateFormat('MMMM yyyy', 'id_ID').format(now)} • $totalPerWeek jam pelajaran per minggu',
                            style: const TextStyle(fontSize: 12.5, color: AppColors.textMuted),
                          ),
                        ],
                      ),
                    ),
                    // Riwayat presensi per pertemuan (pertemuan lampau hanya dilihat).
                    OutlinedButton.icon(
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const AttendanceHistoryScreen()),
                      ),
                      icon: const Icon(Icons.history, size: 18),
                      label: const Text('Riwayat'),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 85,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: _shortDays.length,
              itemBuilder: (context, index) {
                final isSelected = index == _selectedDayIndex;
                final dayLessons =
                    teacher.weekSchedules[TeacherProvider.schoolDays[index]] ?? const <TeacherSchedule>[];
                final hasLessons = dayLessons.isNotEmpty;
                final allCancelled = hasLessons && dayLessons.every((l) => l.isCancelled);

                return GestureDetector(
                  onTap: () => setState(() => _selectedDayIndex = index),
                  child: Container(
                    width: 62,
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    decoration: BoxDecoration(
                      color: isSelected ? AppColors.brandBlue : Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: isSelected
                            ? Colors.transparent
                            : index == todayIndex
                                ? AppColors.brandBlue
                                : AppColors.border,
                      ),
                      boxShadow: isSelected
                          ? [
                              BoxShadow(
                                color: AppColors.brandBlue.withValues(alpha: 0.3),
                                blurRadius: 8,
                                offset: const Offset(0, 4),
                              ),
                            ]
                          : [],
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          _shortDays[index],
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: isSelected ? Colors.white70 : AppColors.textMuted,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${dates[index].day}',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: isSelected ? Colors.white : AppColors.textDark,
                          ),
                        ),
                        const SizedBox(height: 4),
                        // Titik kecil = ada jadwal di hari itu; oranye = semuanya ditiadakan.
                        Container(
                          width: 5,
                          height: 5,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: !hasLessons
                                ? Colors.transparent
                                : allCancelled
                                    ? AppColors.warningOrange
                                    : (isSelected ? Colors.white : AppColors.brandBlue),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: RefreshIndicator(
              onRefresh: _refresh,
              child: _buildLessons(teacher, lessons, isToday: _selectedDayIndex == todayIndex, now: now),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLessons(
    TeacherProvider teacher,
    List<TeacherSchedule> lessons, {
    required bool isToday,
    required DateTime now,
  }) {
    if (teacher.isLoadingWeek && teacher.weekSchedules.values.every((l) => l.isEmpty)) {
      return const Center(child: CircularProgressIndicator());
    }

    final error = teacher.weekErrorMessage;
    if (error != null || lessons.isEmpty) {
      // Tetap bisa digulir supaya tarik-untuk-refresh berfungsi.
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(32),
        children: [
          const SizedBox(height: 40),
          Icon(
            error != null ? Icons.cloud_off_outlined : Icons.event_available_outlined,
            size: 48,
            color: AppColors.textFaint,
          ),
          const SizedBox(height: 12),
          Text(
            error ?? 'Tidak ada jadwal mengajar di hari ini.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, color: AppColors.textMuted),
          ),
          if (error != null) ...[
            const SizedBox(height: 16),
            Center(child: FilledButton(onPressed: _refresh, child: const Text('Coba lagi'))),
          ],
        ],
      );
    }

    return ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 20),
      itemCount: lessons.length,
      itemBuilder: (context, index) {
        final lesson = lessons[index];
        final status = _statusOf(lesson, isToday: isToday, now: now);
        return Padding(
          padding: const EdgeInsets.only(bottom: 16.0),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 80,
                child: Text(
                  lesson.timeRange,
                  style: const TextStyle(fontSize: 11, color: AppColors.textMuted, fontWeight: FontWeight.w500),
                ),
              ),
              const SizedBox(width: 8),
              Column(
                children: [
                  Container(
                    width: 10,
                    height: 10,
                    decoration: const BoxDecoration(color: AppColors.brandBlue, shape: BoxShape.circle),
                  ),
                  if (index < lessons.length - 1)
                    Container(width: 2, height: lesson.isCancelled ? 120 : 100, color: AppColors.brandBorder),
                ],
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 4,
                        height: 36,
                        decoration: BoxDecoration(color: status.color, borderRadius: BorderRadius.circular(4)),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              lesson.subjectName,
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                                color: lesson.isCancelled ? AppColors.textMuted : AppColors.textDark,
                                decoration: lesson.isCancelled ? TextDecoration.lineThrough : null,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text('Kelas ${lesson.className}', style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
                            const SizedBox(height: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: status.color.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                status.label,
                                style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: status.color),
                              ),
                            ),
                            if (lesson.cancellation case final c?) ...[
                              const SizedBox(height: 4),
                              Text(
                                c.note,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 11.5, color: AppColors.textMuted),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  /// Libur/jam kosong didahulukan; selain itu berdasarkan jam sekarang (hanya untuk hari ini).
  ({String label, Color color}) _statusOf(TeacherSchedule lesson, {required bool isToday, required DateTime now}) {
    if (lesson.cancellation case final c?) return (label: c.typeLabel, color: AppColors.warningText);
    if (!isToday) return (label: 'Terjadwal', color: AppColors.brandBlue);
    return switch (lesson.statusAt(now)) {
      ScheduleStatus.upcoming => (label: 'Akan datang', color: AppColors.brandBlue),
      ScheduleStatus.ongoing => (label: 'Berlangsung', color: AppColors.successText),
      ScheduleStatus.finished => (label: 'Selesai', color: AppColors.textMuted),
    };
  }
}
