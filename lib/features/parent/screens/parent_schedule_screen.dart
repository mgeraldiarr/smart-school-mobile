import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_colors.dart';
import '../../teacher/providers/teacher_provider.dart';
import '../models/child_data.dart';
import '../providers/parent_provider.dart';

/// Jadwal pelajaran mingguan kelas anak (GET /parent/schedules), diatur admin.
class ParentScheduleScreen extends StatefulWidget {
  const ParentScheduleScreen({super.key});

  @override
  State<ParentScheduleScreen> createState() => _ParentScheduleScreenState();
}

class _ParentScheduleScreenState extends State<ParentScheduleScreen> {
  static const _shortDays = ['Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab'];
  static const _colors = [
    AppColors.brandBlue,
    Color(0xFF20A579),
    AppColors.warningOrange,
    Color(0xFF7A63CD),
    AppColors.infoBlue,
  ];

  late int _selectedDay = TeacherProvider.schoolDayIndex(DateTime.now());

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => context.read<ParentProvider>().loadSchedule());
  }

  @override
  Widget build(BuildContext context) {
    final parent = context.watch<ParentProvider>();
    final schedule = parent.schedule;
    final now = DateTime.now();
    final todayIndex = now.weekday == DateTime.sunday ? -1 : now.weekday - 1;
    final lessons = schedule?.lessonsOn(TeacherProvider.schoolDays[_selectedDay]) ?? const <ChildLesson>[];

    return Scaffold(
      backgroundColor: AppColors.pageBackground,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            color: Colors.white,
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Jadwal Pelajaran',
                        style: GoogleFonts.poppins(fontSize: 20, fontWeight: FontWeight.w700, color: AppColors.textDark)),
                    const SizedBox(height: 4),
                    Text(
                      schedule == null ? 'Jadwal mingguan kelas anak' : 'Kelas ${schedule.className}',
                      style: GoogleFonts.poppins(fontSize: 12.5, color: AppColors.textMuted),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 64,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: _shortDays.length,
              itemBuilder: (context, i) {
                final selected = i == _selectedDay;
                final count = schedule?.lessonsOn(TeacherProvider.schoolDays[i]).length ?? 0;
                return GestureDetector(
                  onTap: () => setState(() => _selectedDay = i),
                  child: Container(
                    width: 58,
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    decoration: BoxDecoration(
                      color: selected ? AppColors.brandBlue : Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: selected ? Colors.transparent : (i == todayIndex ? AppColors.brandBlue : AppColors.softBorder),
                      ),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(_shortDays[i],
                            style: GoogleFonts.poppins(
                                fontSize: 13, fontWeight: FontWeight.w700, color: selected ? Colors.white : AppColors.textDark)),
                        Text('$count mapel',
                            style: GoogleFonts.poppins(fontSize: 9.5, color: selected ? Colors.white70 : AppColors.textMuted)),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: RefreshIndicator(
              onRefresh: parent.loadSchedule,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                children: [
                  if (parent.isLoading('schedule') && schedule == null)
                    const Padding(padding: EdgeInsets.all(48), child: Center(child: CircularProgressIndicator()))
                  else if (schedule == null)
                    _message(parent.errorOf('schedule') ?? 'Gagal memuat jadwal.', onRetry: parent.loadSchedule)
                  else if (lessons.isEmpty)
                    _message('Tidak ada pelajaran di hari ini.')
                  else
                    for (final (i, lesson) in lessons.indexed) _lessonCard(lesson, _colors[i % _colors.length]),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _lessonCard(ChildLesson lesson, Color color) => Container(
    margin: const EdgeInsets.only(bottom: 12),
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: AppColors.softBorder),
    ),
    child: Row(
      children: [
        Container(width: 4, height: 44, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(4))),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(lesson.subject, style: GoogleFonts.poppins(fontSize: 14, fontWeight: FontWeight.w700)),
              const SizedBox(height: 2),
              Text(lesson.teacher, style: GoogleFonts.poppins(fontSize: 11.5, color: AppColors.textMuted)),
            ],
          ),
        ),
        Text(lesson.timeRange,
            style: GoogleFonts.poppins(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.brandBlue)),
      ],
    ),
  );

  Widget _message(String text, {VoidCallback? onRetry}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 40),
    child: Column(
      children: [
        Text(text, textAlign: TextAlign.center, style: GoogleFonts.poppins(color: AppColors.textMuted, fontSize: 13)),
        if (onRetry != null) ...[
          const SizedBox(height: 12),
          FilledButton(onPressed: onRetry, child: const Text('Coba lagi')),
        ],
      ],
    ),
  );
}
