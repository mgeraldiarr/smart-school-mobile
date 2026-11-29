import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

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
      height: 45,
      decoration: BoxDecoration(
        border: last
            ? null
            : const Border(bottom: BorderSide(color: Color(0xFFE8EDF5))),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(color: Color(0xFF71829D), fontSize: 11),
            ),
          ),
          Text(
            value,
            style: const TextStyle(
              color: Color(0xFF1D2939),
              fontSize: 11,
              fontWeight: FontWeight.w700,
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
                        onTap: _saving ? null : () => Navigator.pop(context),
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
                            'Verifikasi Kehadiran',
                            style: TextStyle(
                              fontSize: 19,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF0F172A),
                            ),
                          ),
                          SizedBox(height: 2),
                          Text(
                            'Pastikan wajah sesuai dengan siswa',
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
                        color: const Color(0xFF3698F5),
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
                      color: _alreadyRecorded ? const Color(0xFFE7F1FF) : const Color(0xFFFFF0DE),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      _alreadyRecorded
                          ? 'Sudah tercatat ${student.status.label}'
                          : 'Wajah dikenali • Menunggu verifikasi guru',
                      style: TextStyle(
                        fontSize: 9,
                        color: _alreadyRecorded ? const Color(0xFF1971D0) : const Color(0xFFB85A00),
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
                      color: Color(0xFF1D2939),
                    ),
                  ),

                  const SizedBox(height: 5),

                  Text(
                    'NIS ${student.nis} • Kelas ${widget.schedule.className}',
                    style: const TextStyle(
                      fontSize: 11,
                      color: Color(0xFF71829D),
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
                      border: Border.all(color: const Color(0xFFDCE6F3)),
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
                      border: Border.all(color: const Color(0xFFDCE6F3)),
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
                                color: Color(0xFF0C9C65),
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
                            backgroundColor: const Color(0xFFE4F0E9),
                            valueColor: const AlwaysStoppedAnimation<Color>(
                              Color(0xFF32C184),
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

                  // TOMBOL VERIFIKASI: KIRIM KE SERVER
                  if (!_alreadyRecorded)
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: ElevatedButton(
                        onPressed: _saving ? null : _confirm,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF168F5B),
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
                        foregroundColor: const Color(0xFF0869D5),
                        side: const BorderSide(color: Color(0xFFB5D1F8)),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.refresh, size: 18),
                          const SizedBox(width: 10),
                          Text(
                            _alreadyRecorded ? 'Scan Siswa Lain' : 'Bukan Siswa Ini / Scan Ulang',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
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
