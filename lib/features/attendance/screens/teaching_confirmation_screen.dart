import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_colors.dart';
import 'class_session_screen.dart';
import '../../teacher/models/teacher_schedule.dart';
import '../../teacher/providers/teacher_provider.dart';

// CLASS HALAMAN KONFIRMASI MENGAJAR
// Menekan tombol meminta konfirmasi lewat dialog terlebih dahulu, lalu mencatat
// kehadiran guru di server (POST /teacher/attendance/start) dan membuka Sesi Kelas.
class TeachingConfirmationScreen extends StatefulWidget {
  final TeacherSchedule schedule;
  final DateTime? now;

  const TeachingConfirmationScreen({
    super.key,
    required this.schedule,
    this.now,
  });

  @override
  State<TeachingConfirmationScreen> createState() => _TeachingConfirmationScreenState();
}

class _TeachingConfirmationScreenState extends State<TeachingConfirmationScreen> {
  bool _saving = false;
  String? _error;

  TeacherSchedule get schedule => widget.schedule;

  Future<bool> _confirmStartDialog() async {
    final message = schedule.presence == TeacherPresence.unavailable
        ? 'Anda sebelumnya melapor berhalangan. Kehadiran Anda pada '
            '${schedule.subjectName} (Kelas ${schedule.className}) akan dicatat hadir sekarang.'
        : 'Kehadiran mengajar Anda pada ${schedule.subjectName} '
            '(Kelas ${schedule.className}) akan dicatat sekarang.';

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text(
          'Mulai Mengajar?',
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w700,
            color: AppColors.textDark,
          ),
        ),
        content: Text(
          message,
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
              'Batal',
              style: TextStyle(color: AppColors.textMuted),
            ),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.brandBlue,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            child: const Text('Ya, Mulai'),
          ),
        ],
      ),
    );
    return confirmed ?? false;
  }

  Future<void> _confirm() async {
    // Sudah dikonfirmasi sebelumnya: langsung ke presensi siswa.
    if (schedule.isStarted) return _openSession();

    if (!await _confirmStartDialog() || !mounted) return;

    setState(() {
      _saving = true;
      _error = null;
    });
    final result = await context.read<TeacherProvider>().startTeaching(schedule);
    if (!mounted) return;
    if (!result.ok) {
      setState(() {
        _saving = false;
        _error = result.message;
      });
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(result.message), behavior: SnackBarBehavior.floating),
    );
    _openSession();
  }

  void _openSession() {
    Navigator.pushReplacement(context, ClassSessionScreen.route(schedule));
  }

  String _statusText(DateTime now) {
    if (schedule.isStarted) {
      return 'Guru Hadir  •  dikonfirmasi ${schedule.confirmedAt!.substring(0, 5).replaceAll(':', '.')}';
    }
    if (!schedule.isStartWindowOpen(now)) {
      final opens = schedule.startMinutes - TeacherSchedule.startEarlyMinutes;
      final hh = (opens ~/ 60).toString().padLeft(2, '0');
      final mm = (opens % 60).toString().padLeft(2, '0');
      return now.hour * 60 + now.minute < opens
          ? 'Konfirmasi dibuka pukul $hh.$mm'
          : 'Jam pelajaran sudah selesai';
    }
    return schedule.presence == TeacherPresence.unavailable
        ? 'Anda sudah melapor berhalangan; konfirmasi bila tetap mengajar'
        : 'Belum dikonfirmasi';
  }

  // WIDGET UNTUK MENAMPILKAN BARIS DETAIL JADWAL
  Widget detailRow(String label, String value, {bool last = false}) {
    return Container(
      constraints: const BoxConstraints(minHeight: 45),
      decoration: BoxDecoration(
        border: last
            ? null
            : const Border(bottom: BorderSide(color: Color(0xFFE7EDF5))),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(fontSize: 11, color: Color(0xFF71829D)),
            ),
          ),
          Text(
            value,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: Color(0xFF1D2939),
            ),
          ),
        ],
      ),
    );
  }

  // FUNGSI UNTUK MEMBANGUN HALAMAN
  @override
  Widget build(BuildContext context) {
    final now = widget.now ?? DateTime.now();
    final today = DateFormat(
      'EEEE, d MMMM yyyy',
      'id_ID',
    ).format(now);
    final canPress = !_saving && (schedule.isStarted || schedule.isStartWindowOpen(now));

    return Scaffold(
      backgroundColor: const Color(0xFFF5F8FD),
      body: Column(
        children: [
          // HEADER HALAMAN
          Container(
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(bottom: BorderSide(color: Color(0xFFE2E8F0))),
            ),
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
                child: Row(
                  children: [
                    Material(
                      color: const Color(0xFFEAF3FE),
                      borderRadius: BorderRadius.circular(14),
                      child: InkWell(
                        onTap: () => Navigator.pop(context),
                        borderRadius: BorderRadius.circular(14),
                        child: const SizedBox(
                          width: 44,
                          height: 44,
                          child: Icon(
                            Icons.chevron_left_rounded,
                            color: Color(0xFF1A6FCC),
                            size: 26,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Konfirmasi Mengajar',
                            style: TextStyle(
                              fontSize: 19,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF0F172A),
                            ),
                          ),
                          SizedBox(height: 2),
                          Text(
                            'Pastikan detail jadwal sudah benar',
                            style: TextStyle(
                              fontSize: 12,
                              color: Color(0xFF64748B),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // KONTEN UTAMA HALAMAN
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: [
                    // KARTU MATA PELAJARAN
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFF196CC7), Color(0xFF278BE0)],
                        ),
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.menu_book_outlined,
                            color: Colors.white,
                            size: 40,
                          ),
                          const SizedBox(width: 15),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'MATA PELAJARAN',
                                style: TextStyle(
                                  fontSize: 9,
                                  color: Colors.white70,
                                ),
                              ),
                              const SizedBox(height: 5),
                              Text(
                                schedule.subjectName,
                                style: const TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                ),
                              ),
                              Text(
                                'Kelas ${schedule.className}',
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: Colors.white70,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 18),

                    // KARTU DETAIL JADWAL
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 15),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(17),
                        border: Border.all(color: const Color(0xFFDDE7F3)),
                      ),
                      child: Column(
                        children: [
                          detailRow('Mata Pelajaran', schedule.subjectName),
                          detailRow('Kelas', schedule.className),
                          detailRow('Jam', schedule.timeRange),
                          if (schedule.isSubstitute)
                            detailRow('Menggantikan', schedule.originalTeacherName ?? '-'),
                          detailRow('Tanggal', today, last: true),
                        ],
                      ),
                    ),

                    const SizedBox(height: 17),

                    // INFORMASI SEBELUM MENGAJAR
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: const Color(0xFFE8F2FF),
                        borderRadius: BorderRadius.circular(15),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.info_outline, color: Color(0xFF1971D0)),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              schedule.isStarted
                                  ? 'Kehadiran Anda sudah tercatat. Lanjutkan presensi siswa.'
                                  : 'Siap memulai pembelajaran? Kehadiran Anda dicatat saat dikonfirmasi. '
                                      'Konfirmasi dibuka ${TeacherSchedule.startEarlyMinutes} menit sebelum '
                                      'pelajaran dimulai sampai jam selesai.',
                              style: const TextStyle(
                                fontSize: 10,
                                color: Color(0xFF286FC2),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                    if (_error != null) ...[
                      const SizedBox(height: 14),
                      Text(
                        _error!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 11.5, color: Color(0xFFC62828)),
                      ),
                    ],

                    const SizedBox(height: 18),

                    // TOMBOL KONFIRMASI: CATAT KEHADIRAN GURU LALU BUKA PEMINDAI
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: ElevatedButton(
                        onPressed: canPress ? _confirm : null,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF1971D0),
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            if (_saving)
                              const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                              )
                            else
                              const Icon(Icons.check, size: 18),
                            const SizedBox(width: 10),
                            Text(
                              schedule.isStarted ? 'Lanjutkan Presensi Siswa' : 'Konfirmasi Mulai Mengajar',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                    const SizedBox(height: 20),

                    // STATUS GURU
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: schedule.isStarted ? const Color(0xFF10B981) : const Color(0xFFF59E0B),
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                          _statusText(now),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                            color: Color(0xFF64748B),
                          ),
                        ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
  }
}
