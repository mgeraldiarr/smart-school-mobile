import 'package:flutter/material.dart';

import 'class_session_screen.dart';
import '../../../core/constants/app_colors.dart';
import '../../teacher/models/teacher_schedule.dart';

// CLASS HALAMAN ABSENSI BERHASIL
// Dibuka dari layar verifikasi setelah server menyimpan presensi wajah.
// "Scan Siswa Berikutnya" kembali ke pemindai yang sama (kamera & data wajah
// kelas tidak perlu dimuat ulang).
class AttendanceSuccessScreen extends StatelessWidget {
  final TeacherSchedule schedule;
  final String studentName;

  /// Jam masuk dari server, contoh "07.31".
  final String? checkInTime;

  const AttendanceSuccessScreen({
    super.key,
    required this.schedule,
    required this.studentName,
    this.checkInTime,
  });

  // FUNGSI UNTUK MEMBANGUN HALAMAN
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.pageBackground,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            children: [
              const Spacer(flex: 4),

              // IKON CENTANG BERHASIL
              Container(
                width: 110,
                height: 110,
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: const Color(0xFFB7F0D7)),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x10159968),
                      blurRadius: 20,
                      offset: Offset(0, 8),
                    ),
                  ],
                ),
                child: Container(
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      colors: [Color(0xFF31C783), Color(0xFF119968)],
                    ),
                  ),
                  child: const Icon(
                    Icons.check_rounded,
                    color: Colors.white,
                    size: 42,
                  ),
                ),
              ),

              const SizedBox(height: 23),

              // JUDUL ABSENSI BERHASIL
              const Text(
                'Absensi Berhasil',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textDark,
                ),
              ),

              const SizedBox(height: 11),

              // DESKRIPSI ABSENSI
              Text(
                '$studentName tercatat hadir pada '
                'mata pelajaran ${schedule.subjectName}.',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 12,
                  height: 1.65,
                  color: AppColors.textMuted,
                ),
              ),

              if (checkInTime != null) ...[
                const SizedBox(height: 15),

                // WAKTU ABSENSI (DARI SERVER)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.brandTint,
                    borderRadius: BorderRadius.circular(30),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.access_time_rounded,
                        color: AppColors.brandBlue,
                        size: 17,
                      ),
                      const SizedBox(width: 9),
                      Text(
                        '$checkInTime WIB',
                        style: const TextStyle(
                          color: AppColors.brandBlue,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              const SizedBox(height: 34),

              // TOMBOL SCAN SISWA BERIKUTNYA: KEMBALI KE PEMINDAI
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton(
                  onPressed: () => Navigator.pop(context),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.brandBlue,
                    foregroundColor: Colors.white,
                    elevation: 7,
                    shadowColor: const Color(0x351971D0),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.center_focus_strong_rounded, size: 18),
                      SizedBox(width: 10),
                      Text(
                        'Scan Siswa Berikutnya',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 10),

              // TOMBOL LIHAT DAFTAR KEHADIRAN
              SizedBox(
                width: double.infinity,
                height: 48,
                child: OutlinedButton(
                  // Kembali ke Sesi Kelas (melewati pemindai).
                  onPressed: () => Navigator.popUntil(
                    context,
                    (route) => route.settings.name == ClassSessionScreen.routeName || route.isFirst,
                  ),
                  style: OutlinedButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: AppColors.brandBlue,
                    side: const BorderSide(color: AppColors.brandBorder),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: const Text(
                    'Lihat Daftar Kehadiran',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                ),
              ),

              const Spacer(flex: 5),
            ],
          ),
        ),
      ),
    );
  }
}
