import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/constants/app_colors.dart';
import '../models/attendance_session.dart';
import '../models/face_gallery.dart';
import '../providers/face_attendance_controller.dart';
import 'attendance_success_screen.dart';
import '../../teacher/models/teacher_schedule.dart';

// CLASS HALAMAN VERIFIKASI KEHADIRAN
// Guru memastikan siswa yang dikenali HP memang orang di depan kamera,
// baru kemudian presensi dikirim ke server (POST /attendance/face-scan).
class AttendanceVerificationScreen extends StatefulWidget {
  final TeacherSchedule schedule;
  final FaceAttendanceController controller;
  final GalleryStudent student;
  final double similarity;

  /// Potongan wajah dari foto scan.
  final Uint8List facePhoto;
  final DateTime detectedAt;

  const AttendanceVerificationScreen({
    super.key,
    required this.schedule,
    required this.controller,
    required this.student,
    required this.similarity,
    required this.facePhoto,
    required this.detectedAt,
  });

  @override
  State<AttendanceVerificationScreen> createState() => _AttendanceVerificationScreenState();
}

class _AttendanceVerificationScreenState extends State<AttendanceVerificationScreen> {
  bool _saving = false;
  String? _error;

  bool get _alreadyRecorded => widget.student.status != AttendanceStatus.belumAbsen;

  Future<void> _confirm() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    final result = await widget.controller.submit(widget.student, widget.similarity);
    if (!mounted) return;

    switch (result.outcome) {
      case ScanOutcome.recorded:
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (_) => AttendanceSuccessScreen(
              schedule: widget.schedule,
              studentName: widget.student.name,
              checkInTime: result.checkInTime,
            ),
          ),
        );
      case ScanOutcome.alreadyRecorded:
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(result.message), behavior: SnackBarBehavior.floating),
        );
        Navigator.pop(context);
      case ScanOutcome.failed:
        setState(() {
          _saving = false;
          _error = result.message;
        });
    }
  }

  // WIDGET UNTUK MENAMPILKAN DETAIL SISWA
  Widget detailRow(String label, String value, {bool last = false}) {
    return Container(
      constraints: const BoxConstraints(minHeight: 45),
      padding: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(
        border: last
            ? null
            : const Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(color: AppColors.textMuted, fontSize: 11),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 2,
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: const TextStyle(
                color: AppColors.textDark,
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // FUNGSI UNTUK MEMBANGUN HALAMAN VERIFIKASI
  @override
  Widget build(BuildContext context) {
    final percent = (widget.similarity * 100).round();
    final student = widget.student;

    return Scaffold(
      backgroundColor: AppColors.pageBackground,
      body: Column(
        children: [
          // HEADER HALAMAN
          Container(
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(bottom: BorderSide(color: AppColors.border)),
            ),
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
                child: Row(
                  children: [
                    Material(
                      color: AppColors.brandTint,
                      borderRadius: BorderRadius.circular(14),
                      child: InkWell(
                        onTap: _saving ? null : () => Navigator.pop(context),
                        borderRadius: BorderRadius.circular(14),
                        child: const SizedBox(
                          width: 44,
                          height: 44,
                          child: Icon(
                            Icons.chevron_left_rounded,
                            color: AppColors.brandBlue,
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
                            'Verifikasi Kehadiran',
                            style: TextStyle(
                              fontSize: 19,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textDark,
                            ),
                          ),
                          SizedBox(height: 2),
                          Text(
                            'Pastikan wajah sesuai dengan siswa',
                            style: TextStyle(
                              fontSize: 12,
                              color: AppColors.textMuted,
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

          // KONTEN HALAMAN
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
              child: Column(
                children: [
                  // FOTO WAJAH HASIL SCAN
                  Container(
                    width: 104,
                    height: 104,
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.white,
                      border: Border.all(
                        color: AppColors.brandBlueBright,
                        width: 3,
                      ),
                    ),
                    child: ClipOval(
                      child: Image.memory(widget.facePhoto, fit: BoxFit.cover),
                    ),
                  ),

                  const SizedBox(height: 11),

                  // STATUS VERIFIKASI
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: _alreadyRecorded ? AppColors.brandTint : AppColors.warningTint,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      _alreadyRecorded
                          ? 'Sudah tercatat ${student.status.label}'
                          : 'Wajah dikenali • Menunggu verifikasi guru',
                      style: TextStyle(
                        fontSize: 9,
                        color: _alreadyRecorded ? AppColors.brandBlue : AppColors.warningText,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),

                  const SizedBox(height: 12),

                  // NAMA DAN IDENTITAS SISWA
                  Text(
                    student.name,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textDark,
                    ),
                  ),

                  const SizedBox(height: 5),

                  Text(
                    'NIS ${student.nis} • Kelas ${widget.schedule.className}',
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.textMuted,
                    ),
                  ),

                  const SizedBox(height: 19),

                  // KARTU DETAIL KEHADIRAN
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 15,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(17),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Column(
                      children: [
                        detailRow('Mata Pelajaran', widget.schedule.subjectName),
                        detailRow('Kelas', widget.schedule.className),
                        detailRow(
                          'Waktu Terdeteksi',
                          '${DateFormat('HH.mm').format(widget.detectedAt)} WIB',
                          last: true,
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 17),

                  // KARTU PERSENTASE KECOCOKAN WAJAH
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(15),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Column(
                      children: [
                        // LABEL DAN PERSENTASE
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              'Kecocokan wajah',
                              style: TextStyle(fontSize: 11),
                            ),
                            Text(
                              '$percent%',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: AppColors.successText,
                              ),
                            ),
                          ],
                        ),

                        const SizedBox(height: 10),

                        // PROGRESS BAR KECOCOKAN
                        ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: LinearProgressIndicator(
                            value: widget.similarity.clamp(0, 1).toDouble(),
                            minHeight: 6,
                            backgroundColor: AppColors.successTint,
                            valueColor: const AlwaysStoppedAnimation<Color>(
                              AppColors.successGreen,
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
                      style: const TextStyle(fontSize: 11.5, color: AppColors.dangerText),
                    ),
                  ],

                  const SizedBox(height: 18),

                  // TOMBOL VERIFIKASI: KIRIM KE SERVER
                  if (!_alreadyRecorded)
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: ElevatedButton(
                        onPressed: _saving ? null : _confirm,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.successText,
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
                              _saving ? 'Menyimpan...' : 'Verifikasi Hadir',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                  const SizedBox(height: 10),

                  // TOMBOL TOLAK: KEMBALI KE PEMINDAI
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: OutlinedButton(
                      onPressed: _saving ? null : () => Navigator.pop(context),
                      style: OutlinedButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: AppColors.brandBlue,
                        side: const BorderSide(color: AppColors.brandBorder),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.refresh, size: 18),
                          const SizedBox(width: 10),
                          Flexible(
                            child: Text(
                              _alreadyRecorded ? 'Scan Siswa Lain' : 'Bukan Siswa Ini / Scan Ulang',
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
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
