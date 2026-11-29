import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_colors.dart';
import '../../attendance/models/attendance_session.dart';
import '../models/child_data.dart';
import '../providers/parent_provider.dart';

/// Rekap dan riwayat presensi anak per bulan (GET /parent/attendance-recap).
class ParentAttendanceScreen extends StatefulWidget {
  const ParentAttendanceScreen({super.key});

  @override
  State<ParentAttendanceScreen> createState() => _ParentAttendanceScreenState();
}

class _ParentAttendanceScreenState extends State<ParentAttendanceScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => context.read<ParentProvider>().loadRecap());
  }

  void _shiftMonth(ParentProvider parent, int delta) {
    final m = parent.recapMonth;
    parent.loadRecap(DateTime(m.year, m.month + delta));
  }

  @override
  Widget build(BuildContext context) {
    final parent = context.watch<ParentProvider>();
    final recap = parent.recap;
    final month = parent.recapMonth;
    final now = DateTime.now();
    final isCurrentMonth = month.year == now.year && month.month == now.month;

    return Scaffold(
      backgroundColor: AppColors.pageBackground,
      body: Column(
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
                    Text('Kehadiran',
                        style: GoogleFonts.poppins(fontSize: 20, fontWeight: FontWeight.w700, color: AppColors.textDark)),
                    const SizedBox(height: 4),
                    Text(
                      parent.today == null ? 'Rekap presensi per bulan' : '${parent.today!.name} • Kelas ${parent.today!.className}',
                      style: GoogleFonts.poppins(fontSize: 12.5, color: AppColors.textMuted),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: parent.loadRecap,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
                children: [
                  Row(
                    children: [
                      IconButton(
                        onPressed: () => _shiftMonth(parent, -1),
                        icon: const Icon(Icons.chevron_left_rounded),
                        tooltip: 'Bulan sebelumnya',
                      ),
                      Expanded(
                        child: Text(
                          DateFormat('MMMM yyyy', 'id_ID').format(month),
                          textAlign: TextAlign.center,
                          style: GoogleFonts.poppins(fontSize: 15, fontWeight: FontWeight.w700),
                        ),
                      ),
                      IconButton(
                        onPressed: isCurrentMonth ? null : () => _shiftMonth(parent, 1),
                        icon: const Icon(Icons.chevron_right_rounded),
                        tooltip: 'Bulan berikutnya',
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  if (parent.isLoading('recap') && recap == null)
                    const Padding(padding: EdgeInsets.all(48), child: Center(child: CircularProgressIndicator()))
                  else if (recap == null)
                    _message(parent.errorOf('recap') ?? 'Gagal memuat rekap.', onRetry: parent.loadRecap)
                  else ...[
                    _summary(recap),
                    const SizedBox(height: 20),
                    Text('Riwayat Kehadiran',
                        style: GoogleFonts.poppins(color: AppColors.slateText, fontSize: 16, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 12),
                    if (recap.days.isEmpty)
                      _message('Belum ada catatan presensi di bulan ini.')
                    else
                      for (final day in recap.days) _dayCard(day),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _summary(AttendanceRecap recap) {
    final rate = recap.attendanceRate;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(colors: [Color(0xFF1560C4), Color(0xFF2B8FEB)]),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Persentase kehadiran', style: GoogleFonts.poppins(color: Colors.white70, fontSize: 12)),
          Text(rate == null ? '-' : '$rate%',
              style: GoogleFonts.poppins(color: Colors.white, fontSize: 32, fontWeight: FontWeight.w800)),
          Text(
            recap.total == 0 ? 'Belum ada catatan' : '${recap.hadir} hadir dari ${recap.total} pertemuan',
            style: GoogleFonts.poppins(color: Colors.white70, fontSize: 11.5),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              for (final (status, count) in [
                (AttendanceStatus.hadir, recap.hadir),
                (AttendanceStatus.sakit, recap.sakit),
                (AttendanceStatus.izin, recap.izin),
                (AttendanceStatus.alpa, recap.alpa),
              ])
                Expanded(
                  child: Container(
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(12)),
                    child: Column(
                      children: [
                        Text('$count', style: GoogleFonts.poppins(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700)),
                        Text(status.label, style: GoogleFonts.poppins(color: Colors.white70, fontSize: 10)),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _dayCard(RecapDay day) => Container(
    margin: const EdgeInsets.only(bottom: 12),
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: AppColors.softBorder),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(DateFormat('EEEE, d MMMM yyyy', 'id_ID').format(day.date),
            style: GoogleFonts.poppins(fontWeight: FontWeight.w700, fontSize: 13)),
        const SizedBox(height: 8),
        for (final r in day.records)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(r.subject, style: GoogleFonts.poppins(fontSize: 12.5, fontWeight: FontWeight.w600)),
                      Text(
                        [r.timeRange, if (r.checkInTime != null) 'masuk ${r.checkInTime}'].join(' • '),
                        style: GoogleFonts.poppins(fontSize: 11, color: AppColors.slateMuted),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(color: r.status.color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(10)),
                  child: Text(r.status.label,
                      style: GoogleFonts.poppins(fontSize: 11, fontWeight: FontWeight.w700, color: r.status.color)),
                ),
              ],
            ),
          ),
      ],
    ),
  );

  Widget _message(String text, {VoidCallback? onRetry}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 32),
    child: Column(
      children: [
        Text(text, textAlign: TextAlign.center, style: GoogleFonts.poppins(color: AppColors.slateMuted, fontSize: 13)),
        if (onRetry != null) ...[
          const SizedBox(height: 12),
          FilledButton(onPressed: onRetry, child: const Text('Coba lagi')),
        ],
      ],
    ),
  );
}
