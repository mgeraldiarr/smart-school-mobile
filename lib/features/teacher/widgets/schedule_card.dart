import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../core/constants/app_colors.dart';
import '../models/teacher_schedule.dart';

/// Kartu jadwal mengajar hari ini. Tombolnya mengikuti keadaan pelajaran:
/// - belum dikonfirmasi & waktu konfirmasi dibuka: Mulai Mengajar (+ Berhalangan)
/// - sudah dikonfirmasi: Lanjutkan Presensi
/// - sudah selesai: Lihat Kehadiran (koreksi manual sampai akhir hari)
/// - diserahkan ke guru pengganti atau ditiadakan (libur/jam kosong): tanpa tombol
/// Tanpa callback, kartu hanya menampilkan info.
class ScheduleCard extends StatelessWidget {
  final TeacherSchedule schedule;
  final ScheduleStatus status;
  final bool isNext;

  /// Kartu utama (pelajaran yang sedang/akan berlangsung) diberi bingkai biru.
  final bool highlight;
  final VoidCallback? onStart;
  final VoidCallback? onOpenSession;
  final VoidCallback? onUnavailable;

  const ScheduleCard({
    super.key,
    required this.schedule,
    required this.status,
    this.isNext = false,
    this.highlight = false,
    this.onStart,
    this.onOpenSession,
    this.onUnavailable,
  });

  bool get _isActive => highlight;

  /// Tombol utama (label, aksi), atau null bila tidak ada.
  (String, VoidCallback?)? _primaryAction(DateTime now) {
    if (schedule.handedOver || schedule.isCancelled || onOpenSession == null) return null;
    if (status == ScheduleStatus.finished) return ('Lihat Kehadiran', onOpenSession);
    if (schedule.isStarted) return ('Lanjutkan Presensi', onOpenSession);
    if (schedule.isStartWindowOpen(now)) return ('Mulai Mengajar', onStart);
    return null;
  }

  /// "24/30 sudah diabsen • 22 hadir" setelah pelajaran dimulai/selesai.
  String? get _summaryText {
    final s = schedule.summary;
    if (s == null || s.total == 0) return null;
    if (!schedule.isStarted && status != ScheduleStatus.finished) return null;
    return '${s.recorded}/${s.total} sudah diabsen • ${s.hadir} hadir';
  }

  /// Keterangan kehadiran guru hari ini (dari GET /teacher/schedules?date=).
  (String, Color)? get _presenceNote {
    if (schedule.cancellation case final c?) return (c.label, AppColors.warningOrange);
    if (schedule.isSubstitute) {
      return ('Anda menggantikan ${schedule.originalTeacherName ?? 'guru lain'}', AppColors.brandBlue);
    }
    return switch (schedule.presence) {
      TeacherPresence.substituted => (
        'Diajar guru pengganti: ${schedule.substituteTeacherName ?? '-'}',
        AppColors.warningOrange,
      ),
      TeacherPresence.unavailable => ('Anda melapor berhalangan • menunggu pengganti', AppColors.warningOrange),
      TeacherPresence.present => (
        'Hadir • dikonfirmasi ${schedule.confirmedAt?.substring(0, 5).replaceAll(':', '.') ?? ''}',
        AppColors.successGreen,
      ),
      TeacherPresence.notConfirmed => null,
    };
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final primary = _primaryAction(now);
    final showUnavailable = onUnavailable != null && schedule.canReportUnavailable(now);

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: _isActive
              ? AppColors.brandBlue.withValues(alpha: 0.18)
              : AppColors.border.withValues(alpha: 0.7),
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.brandBlue.withValues(alpha: 0.06),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Aksen biru di sisi kiri
              Container(
                width: 4,
                color: _isActive
                    ? AppColors.brandBlueBright
                    : AppColors.brandBlueBright.withValues(alpha: 0.8),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(
                            Icons.schedule_rounded,
                            size: 15,
                            color: AppColors.brandBlue,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            schedule.timeRange,
                            style: GoogleFonts.poppins(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: AppColors.brandBlue,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  schedule.subjectName,
                                  style: GoogleFonts.poppins(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.textDark,
                                    height: 1.3,
                                  ),
                                ),
                                Text(
                                  'Kelas ${schedule.className}',
                                  style: GoogleFonts.poppins(
                                    fontSize: 12,
                                    color: AppColors.textMuted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          _StatusBadge(status: status, isNext: isNext, cancelled: schedule.isCancelled),
                        ],
                      ),
                      if (_presenceNote != null) ...[
                        const SizedBox(height: 10),
                        _PresenceNote(
                          text: _presenceNote!.$1,
                          color: _presenceNote!.$2,
                          icon: schedule.isCancelled ? Icons.event_busy_outlined : Icons.person_pin_outlined,
                        ),
                      ],
                      if (_summaryText != null) ...[
                        const SizedBox(height: 6),
                        _PresenceNote(text: _summaryText!, color: AppColors.brandBlue, icon: Icons.groups_outlined),
                      ],
                      if (onOpenSession != null &&
                          !schedule.handedOver &&
                          !schedule.isCancelled &&
                          !schedule.isStarted &&
                          status == ScheduleStatus.upcoming &&
                          !schedule.isStartWindowOpen(now)) ...[
                        const SizedBox(height: 6),
                        _PresenceNote(
                          text: 'Konfirmasi mengajar dibuka pukul ${schedule.startWindowOpensAt}',
                          color: AppColors.textMuted,
                          icon: Icons.lock_clock_outlined,
                        ),
                      ],
                      if (primary != null || showUnavailable) ...[
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            if (primary != null)
                              Expanded(
                                child: _ActionButton(
                                  label: primary.$1,
                                  filled: true,
                                  onPressed: primary.$2,
                                ),
                              ),
                            if (primary != null && showUnavailable) const SizedBox(width: 10),
                            if (showUnavailable)
                              Expanded(
                                child: _ActionButton(
                                  label: 'Berhalangan',
                                  filled: false,
                                  onPressed: onUnavailable,
                                ),
                              ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PresenceNote extends StatelessWidget {
  final String text;
  final Color color;
  final IconData icon;

  const _PresenceNote({required this.text, required this.color, this.icon = Icons.person_pin_outlined});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 15, color: color),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            text,
            style: GoogleFonts.poppins(fontSize: 11.5, fontWeight: FontWeight.w600, color: color),
          ),
        ),
      ],
    );
  }
}

class _StatusBadge extends StatelessWidget {
  final ScheduleStatus status;
  final bool isNext;
  final bool cancelled;

  const _StatusBadge({required this.status, required this.isNext, this.cancelled = false});

  @override
  Widget build(BuildContext context) {
    final (label, color) = cancelled ? ('Ditiadakan', AppColors.warningOrange) : switch (status) {
      ScheduleStatus.ongoing => ('Berlangsung', AppColors.successGreen),
      ScheduleStatus.finished => ('Selesai', AppColors.textMuted),
      ScheduleStatus.upcoming when isNext => (
        'Berikutnya',
        AppColors.brandBlue,
      ),
      ScheduleStatus.upcoming => ('Belum Dimulai', AppColors.warningOrange),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: GoogleFonts.poppins(
          fontSize: 10.5,
          fontWeight: FontWeight.w600,
          color: Color.lerp(color, Colors.black, 0.15),
        ),
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  final String label;
  final bool filled;
  final VoidCallback? onPressed;

  const _ActionButton({
    required this.label,
    required this.filled,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final textStyle = GoogleFonts.poppins(
      fontSize: 12.5,
      fontWeight: FontWeight.w600,
    );
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
    );

    if (!filled) {
      return SizedBox(
        height: 42,
        child: OutlinedButton(
          onPressed: onPressed,
          style: OutlinedButton.styleFrom(
            foregroundColor: AppColors.brandBlue,
            side: BorderSide(
              color: AppColors.brandBlue.withValues(alpha: 0.35),
              width: 1.2,
            ),
            shape: shape,
          ),
          child: Text(label, style: textStyle),
        ),
      );
    }

    return Container(
      height: 42,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: AppColors.brandBlue.withValues(alpha: 0.3),
            blurRadius: 12,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: ElevatedButton(
        onPressed: onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.brandBlue,
          foregroundColor: Colors.white,
          elevation: 0,
          shape: shape,
        ),
        child: Text(label, style: textStyle),
      ),
    );
  }
}
