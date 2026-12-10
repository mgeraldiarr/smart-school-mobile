import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_colors.dart';
import '../../attendance/models/attendance_session.dart';
import '../../auth/providers/auth_provider.dart';
import '../../notifications/providers/notification_provider.dart';
import '../../notifications/widgets/unread_badge.dart';
import '../../questions/providers/question_provider.dart';
import '../../questions/widgets/question_entry_card.dart';
import '../../teacher/models/student_grade.dart' show GradePredicate, formatScore;
import '../models/child_data.dart';
import '../models/parent_profile.dart';
import '../providers/parent_provider.dart';

/// Beranda wali murid: status anak hari ini, rekap kehadiran bulan ini,
/// rata-rata nilai, pelajaran berikutnya, dan presensi terbaru (semua dari server).
class ParentDashboardScreen extends StatefulWidget {
  final VoidCallback? onOpenAttendance;
  final VoidCallback? onOpenSchedule;
  final VoidCallback? onOpenNotifications;

  const ParentDashboardScreen({
    super.key,
    this.onOpenAttendance,
    this.onOpenSchedule,
    this.onOpenNotifications,
  });

  @override
  State<ParentDashboardScreen> createState() => _ParentDashboardScreenState();
}

class _ParentDashboardScreenState extends State<ParentDashboardScreen> with WidgetsBindingObserver {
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

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _refresh() async {
    await Future.wait([
      context.read<ParentProvider>().loadDashboard(),
      context.read<NotificationProvider>().refresh(),
      context.read<QuestionProvider>().refresh(),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final parent = context.watch<ParentProvider>();
    final profile = ParentProfile.fromUserData(context.watch<AuthProvider>().userData);
    // Anak yang sedang ditampilkan; sebelum data server datang, pakai data login.
    final login = profile.childById(parent.studentId);
    final today = parent.today;
    final now = DateTime.now();

    final studentName = today?.name ?? login?.fullName ?? '-';
    final className = today?.className ?? login?.className ?? '-';
    final nis = today?.nis ?? login?.nis ?? '-';
    final recap = parent.recap;
    final grades = parent.grades;
    final next = today?.nextLesson(now);
    final latest = today?.latestRecorded;
    final monthLabel = DateFormat('MMMM yyyy', 'id_ID').format(parent.recapMonth);

    return RefreshIndicator(
      onRefresh: _refresh,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverToBoxAdapter(child: _header(context)),
          SliverToBoxAdapter(
            child: _studentCard(
              studentName: studentName,
              className: className,
              nis: nis,
              homeroom: today?.homeroomTeacher,
              liveStatus: today?.liveStatus,
              onSwitch: profile.hasManyChildren ? () => _pickChild(profile) : null,
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (parent.errorOf('today') != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(
                        parent.errorOf('today')!,
                        style: GoogleFonts.poppins(fontSize: 12, color: AppColors.dangerRed),
                      ),
                    ),
                  _title('Ringkasan', monthLabel),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: _summaryCard(
                          icon: Icons.check_rounded,
                          value: recap?.attendanceRate == null ? '-' : '${recap!.attendanceRate}%',
                          label: 'Rekap Kehadiran',
                          detail: recap == null || recap.total == 0
                              ? 'Belum ada catatan'
                              : '${recap.hadir} dari ${recap.total} pertemuan',
                          colors: const [AppColors.gradientStart, AppColors.gradientEnd],
                          onTap: widget.onOpenAttendance,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _summaryCard(
                          icon: Icons.bookmark_added_outlined,
                          value: grades?.overallAverage == null ? '-' : formatScore(grades!.overallAverage!),
                          label: 'Rata-rata Nilai',
                          detail: grades?.overallAverage == null
                              ? 'Belum ada nilai'
                              : 'Predikat ${GradePredicate.fromAverage(grades!.overallAverage!).letter} • '
                                  '${GradePredicate.fromAverage(grades.overallAverage!).description}',
                          colors: const [Color(0xFF138A68), Color(0xFF22B083)],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  const QuestionEntryCard(teacher: false),
                  const SizedBox(height: 24),
                  _titleWithAction(
                    'Mata Pelajaran Selanjutnya',
                    next == null ? 'Tidak ada lagi hari ini' : 'Mulai pukul ${next.start}',
                    'Jadwal lengkap',
                    widget.onOpenSchedule,
                  ),
                  const SizedBox(height: 14),
                  if (next != null) _lessonCard(next, badge: ('Berikutnya', AppColors.warningText))
                  else _emptyCard(today == null ? 'Memuat jadwal...' : 'Pelajaran hari ini sudah selesai atau tidak ada jadwal.'),
                  const SizedBox(height: 24),
                  _titleWithAction('Kehadiran Terbaru', 'Hari ini', 'Lihat semua', widget.onOpenAttendance),
                  const SizedBox(height: 14),
                  if (latest != null)
                    _lessonCard(latest, badge: (latest.status.label, latest.status.color), showCheckIn: true)
                  else
                    _emptyCard('Belum ada presensi yang tercatat hari ini.'),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _title(String title, String subtitle) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(title, style: GoogleFonts.poppins(fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.textDark)),
      const SizedBox(height: 2),
      Text(subtitle, style: GoogleFonts.poppins(fontSize: 12, color: AppColors.textMuted)),
    ],
  );

  Widget _titleWithAction(String title, String subtitle, String action, VoidCallback? onTap) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(child: _title(title, subtitle)),
      TextButton(
        onPressed: onTap,
        style: TextButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          minimumSize: Size.zero,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        child: Text(action, style: GoogleFonts.poppins(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.brandBlue)),
      ),
    ],
  );

  Widget _header(BuildContext context) {
    final topInset = MediaQuery.paddingOf(context).top;

    return Container(
      padding: EdgeInsets.fromLTRB(20, topInset + 16, 20, 24),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.gradientStart, AppColors.gradientEnd],
        ),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
                child: const Icon(Icons.school_outlined, size: 24, color: AppColors.brandBlue),
              ),
              UnreadBadge(
                child: Material(
                  color: Colors.white.withValues(alpha: 0.18),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(color: Colors.white.withValues(alpha: 0.3)),
                  ),
                  child: InkWell(
                    onTap: widget.onOpenNotifications,
                    borderRadius: BorderRadius.circular(12),
                    child: const SizedBox(
                      width: 40,
                      height: 40,
                      child: Icon(Icons.notifications_none_rounded, color: Colors.white, size: 22),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          Text(
            'Selamat Datang, Bapak/Ibu',
            style: GoogleFonts.poppins(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w700, height: 1.3),
          ),
          const SizedBox(height: 4),
          Text(
            'Pantau perkembangan belajar buah hati Anda.',
            style: GoogleFonts.poppins(color: Colors.white.withValues(alpha: 0.85), fontSize: 12.5),
          ),
        ],
      ),
    );
  }

  /// Wali dengan beberapa anak: pilih anak yang ditampilkan di semua tab.
  Future<void> _pickChild(ParentProfile profile) async {
    final parent = context.read<ParentProvider>();
    final current = profile.childById(parent.studentId);
    final picked = await showModalBottomSheet<LinkedStudent>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text('Pilih anak', style: GoogleFonts.poppins(fontSize: 16, fontWeight: FontWeight.w700)),
            ),
            for (final child in profile.children)
              ListTile(
                leading: const Icon(Icons.person_rounded, color: AppColors.brandBlue),
                title: Text(child.fullName, style: GoogleFonts.poppins(fontWeight: FontWeight.w600)),
                subtitle: Text('Kelas ${child.className} • NIS ${child.nis}', style: GoogleFonts.poppins(fontSize: 12)),
                trailing: child.nis == current?.nis ? const Icon(Icons.check_circle, color: AppColors.brandBlue) : null,
                onTap: () => Navigator.pop(ctx, child),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (picked?.id != null && picked!.nis != current?.nis) await parent.selectChild(picked.id!);
  }

  Widget _studentCard({
    required String studentName,
    required String className,
    required String nis,
    required String? homeroom,
    required String? liveStatus,
    VoidCallback? onSwitch,
  }) {
    final present = liveStatus == 'Hadir di Sekolah';
    return Container(
      margin: const EdgeInsets.fromLTRB(20, 18, 20, 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border),
        boxShadow: [
          BoxShadow(color: AppColors.textDark.withValues(alpha: 0.05), blurRadius: 16, offset: const Offset(0, 6)),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 54,
            height: 54,
            decoration: BoxDecoration(color: AppColors.brandTint, borderRadius: BorderRadius.circular(16)),
            child: const Icon(Icons.person_rounded, color: AppColors.brandBlue, size: 30),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'PUTRA/PUTRI ANDA',
                  style: GoogleFonts.poppins(color: AppColors.brandBlue, fontSize: 10.5, fontWeight: FontWeight.w700, letterSpacing: 0.8),
                ),
                const SizedBox(height: 2),
                Text(studentName, style: GoogleFonts.poppins(fontSize: 15.5, fontWeight: FontWeight.w700, color: AppColors.textDark)),
                const SizedBox(height: 2),
                Text('Kelas $className • NIS $nis', style: GoogleFonts.poppins(fontSize: 11.5, color: AppColors.textMuted)),
                if (homeroom != null)
                  Text('Wali kelas: $homeroom', style: GoogleFonts.poppins(fontSize: 11.5, color: AppColors.textMuted)),
                // Di baris sendiri dan boleh turun baris, supaya nama tidak
                // terjepit di HP kecil atau saat huruf HP diperbesar.
                if (liveStatus != null || onSwitch != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Wrap(
                      spacing: 12,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (liveStatus != null)
                          _chip(
                            present ? 'Hadir' : liveStatus,
                            present ? AttendanceStatus.hadir.color : AppColors.textMuted,
                          ),
                        if (onSwitch != null)
                          InkWell(
                            onTap: onSwitch,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 6),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(Icons.swap_horiz_rounded, size: 16, color: AppColors.brandBlue),
                                  const SizedBox(width: 4),
                                  Flexible(
                                    child: Text('Ganti anak',
                                        style: GoogleFonts.poppins(
                                            fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.brandBlue)),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _summaryCard({
    required IconData icon,
    required String value,
    required String label,
    required String detail,
    required List<Color> colors,
    VoidCallback? onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Ink(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: colors),
            borderRadius: BorderRadius.circular(20),
            boxShadow: [BoxShadow(color: colors.first.withValues(alpha: 0.16), blurRadius: 14, offset: const Offset(0, 6))],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(11)),
                child: Icon(icon, color: Colors.white, size: 20),
              ),
              const SizedBox(height: 16),
              Text(value, style: GoogleFonts.poppins(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w800, height: 1.1)),
              const SizedBox(height: 4),
              Text(label, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.poppins(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w700)),
              const SizedBox(height: 2),
              Text(detail, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.poppins(color: Colors.white.withValues(alpha: 0.85), fontSize: 10.5)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _lessonCard(ChildLesson lesson, {required (String, Color) badge, bool showCheckIn = false}) {
    final detail = [
      lesson.actualTeacher,
      lesson.timeRange,
      if (showCheckIn) ?lesson.attendanceInfo,
    ].join(' • ');
    final teacherNote = lesson.teacherNote;
    final noteColor = lesson.teacherStatus == TeacherPresence.present ? AppColors.successGreen : AppColors.warningOrange;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 44,
            child: Text(lesson.start, style: GoogleFonts.poppins(color: AppColors.brandBlue, fontSize: 12.5, fontWeight: FontWeight.w700)),
          ),
          Container(
            width: 4,
            height: 42,
            decoration: BoxDecoration(color: AppColors.brandBlueBright, borderRadius: BorderRadius.circular(4)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(lesson.subject, style: GoogleFonts.poppins(fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.textDark)),
                const SizedBox(height: 3),
                Text(detail, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.poppins(fontSize: 11.5, color: AppColors.textMuted)),
                if (teacherNote != null) ...[
                  const SizedBox(height: 2),
                  Text(teacherNote,
                      style: GoogleFonts.poppins(fontSize: 11, fontWeight: FontWeight.w600, color: noteColor)),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          _chip(badge.$1, badge.$2),
        ],
      ),
    );
  }

  Widget _emptyCard(String text) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: AppColors.border),
    ),
    child: Text(text, style: GoogleFonts.poppins(fontSize: 12, color: AppColors.textMuted)),
  );

  Widget _chip(String label, Color color) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
    decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
    child: Text(label, style: GoogleFonts.poppins(color: color, fontSize: 11.5, fontWeight: FontWeight.w700)),
  );
}
