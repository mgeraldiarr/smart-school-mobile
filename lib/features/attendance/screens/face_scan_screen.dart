import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:camera/camera.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';

import 'package:provider/provider.dart';

import '../../../core/constants/app_colors.dart';
import '../../auth/providers/auth_provider.dart';
import '../../face_recognition/face_capture_pipeline.dart';
import '../../face_recognition/face_embedder.dart';
import '../models/attendance_session.dart';
import '../models/face_gallery.dart';
import '../providers/face_attendance_controller.dart';
import '../../teacher/models/teacher_schedule.dart';
import 'attendance_verification_screen.dart';

// HALAMAN PEMINDAI WAJAH
class FaceScanScreen extends StatefulWidget {
  final TeacherSchedule schedule;

  const FaceScanScreen({super.key, required this.schedule});

  @override
  State<FaceScanScreen> createState() => _FaceScanScreenState();
}

class _FaceScanScreenState extends State<FaceScanScreen> {
  CameraController? cameraController;

  // PENGENALAN WAJAH: model di HP + data wajah siswa kelas ini dari server.
  // Detektor sama dengan pendaftaran admin agar batas 0,75 tetap berlaku.
  late final FaceAttendanceController absensi =
      FaceAttendanceController(scheduleId: widget.schedule.id);
  final detektorFoto = FaceDetector(
    options: FaceDetectorOptions(performanceMode: FaceDetectorMode.accurate),
  );
  FaceEmbedder? embedder;
  FaceCapturePipeline? pipeline;
  String? galatModel;

  // STATUS FLASH, PEMINDAIAN, DAN KAMERA
  bool flashAktif = false;
  bool sedangMemindai = false;
  bool kameraSiap = false;
  bool kameraDepan = false;

  // PESAN INFORMASI
  void tampilkanPesan(String pesan) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(pesan), behavior: SnackBarBehavior.floating),
    );
  }

  // MENGAKTIFKAN KAMERA HP
  Future<void> mulaiKamera() async {
    try {
      final cameras = await availableCameras();

      if (cameras.isEmpty) {
        tampilkanPesan('Kamera tidak ditemukan');
        return;
      }

      final kamera = cameras.firstWhere(
        (camera) => camera.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );

      await pasangKamera(kamera);
    } catch (e) {
      tampilkanPesan('Gagal membuka kamera: $e');
    }
  }

  // MEMASANG KAMERA KE CONTROLLER
  Future<void> pasangKamera(CameraDescription kamera) async {
    setState(() {
      kameraSiap = false;
    });

    await cameraController?.dispose();

    final controller = CameraController(
      kamera,
      ResolutionPreset.high,
      enableAudio: false,
    );

    cameraController = controller;

    try {
      await controller.initialize();

      if (!mounted) return;

      await controller.setFlashMode(FlashMode.off);

      setState(() {
        kameraSiap = true;
        kameraDepan = kamera.lensDirection == CameraLensDirection.front;
        flashAktif = false;
      });
    } catch (e) {
      tampilkanPesan('Kamera gagal diinisialisasi: $e');
    }
  }

  // MENGGANTI KAMERA DEPAN DAN BELAKANG
  Future<void> putarKamera() async {
    final cameras = await availableCameras();

    if (cameras.isEmpty) return;

    final tujuan = kameraDepan
        ? CameraLensDirection.back
        : CameraLensDirection.front;

    final kameraBaru = cameras.where(
      (camera) => camera.lensDirection == tujuan,
    );

    if (kameraBaru.isEmpty) {
      tampilkanPesan('Kamera tidak tersedia');
      return;
    }

    await pasangKamera(kameraBaru.first);
  }

  // MENGAKTIFKAN ATAU MEMATIKAN FLASH
  Future<void> ubahFlash() async {
    if (cameraController == null || !kameraSiap) return;

    try {
      final mode = flashAktif ? FlashMode.off : FlashMode.torch;

      await cameraController!.setFlashMode(mode);

      setState(() {
        flashAktif = !flashAktif;
      });
    } catch (e) {
      tampilkanPesan('Flash tidak tersedia pada kamera ini');
    }
  }

  // MEMUAT MODEL WAJAH DAN DATA WAJAH KELAS
  Future<void> siapkanPengenalan() async {
    final platform = defaultTargetPlatform;
    if (platform != TargetPlatform.android && platform != TargetPlatform.iOS) {
      setState(() => galatModel = 'Pengenalan wajah hanya tersedia di Android dan iOS.');
      return;
    }
    try {
      final model = await FaceEmbedder.load();
      if (!mounted) {
        model.close();
        return;
      }
      embedder = model;
      pipeline = FaceCapturePipeline(embedder: model, detector: detektorFoto);
    } catch (e) {
      if (mounted) setState(() => galatModel = 'Model wajah gagal dimuat: $e');
    }
    await absensi.load();
  }

  // SETELAH BEBERAPA KALI GAGAL, TAWARKAN PRESENSI MANUAL
  static const batasGagal = 2;
  int gagalBeruntun = 0;

  Future<void> tawarkanManual(double kemiripan, double batas) async {
    final keManual = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Wajah belum dikenali'),
        content: Text(
          'Sudah $gagalBeruntun kali tidak dikenali (kemiripan tertinggi ${(kemiripan * 100).round()}%, '
          'batas ${(batas * 100).round()}%). Bisa jadi wajah siswa ini belum didaftarkan, '
          'atau pencahayaan kurang. Absen siswa ini secara manual?',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Scan lagi')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Absen manual')),
        ],
      ),
    );
    gagalBeruntun = 0;
    if (keManual == true && mounted) Navigator.pop(context);
  }

  // DUA SISWA ATAU LEBIH SAMA-SAMA COCOK: GURU YANG MEMILIH
  Future<({GalleryStudent student, double similarity})?> pilihSiswa(FaceIdentification cocok) =>
      showModalBottomSheet(
        context: context,
        showDragHandle: true,
        isScrollControlled: true,
        builder: (ctx) => SafeArea(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const ListTile(
                  title: Text('Siapa siswa ini?', style: TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text('Wajahnya mirip dengan beberapa siswa. Pilih siswa yang ada di depan Anda.'),
                ),
                for (final c in cocok.candidates)
                  ListTile(
                    leading: const Icon(Icons.person_rounded, color: AppColors.brandBlue),
                    title: Text(c.student.name),
                    subtitle: Text('NIS ${c.student.nis} • kemiripan ${(c.similarity * 100).round()}%'),
                    onTap: () => Navigator.pop(ctx, c),
                  ),
              ],
            ),
          ),
        ),
      );

  // MENGAMBIL FOTO, MENCOCOKKAN DI HP, LALU MEMBUKA VERIFIKASI GURU
  Future<void> pindaiWajah() async {
    if (!kameraSiap || cameraController == null || sedangMemindai) {
      return;
    }

    final galeri = absensi.gallery;
    if (galatModel != null || absensi.errorMessage != null) {
      tampilkanPesan(galatModel ?? absensi.errorMessage!);
      return;
    }
    if (pipeline == null || galeri == null) {
      tampilkanPesan('Data wajah kelas masih dimuat. Tunggu sebentar.');
      return;
    }
    if (galeri.students.isEmpty) {
      tampilkanPesan('Belum ada siswa kelas ini yang wajahnya didaftarkan admin. Gunakan Absensi Manual.');
      return;
    }

    try {
      setState(() {
        sedangMemindai = true;
      });

      final foto = await cameraController!.takePicture();
      final waktu = DateTime.now();
      // Di kelas bisa ada siswa lain di belakang: pakai wajah terbesar.
      final hasil = await pipeline!.fromPhoto(foto, requireSingleFace: false);
      if (!mounted) return;

      final tangkapan = hasil.capture;
      if (tangkapan == null) {
        tampilkanPesan(hasil.failure == CaptureFailure.unreadable
            ? 'Foto tidak bisa dibaca. Coba lagi.'
            : 'Wajah tidak terdeteksi. Dekatkan kamera dan pastikan cahaya cukup.');
        return;
      }

      final cocok = absensi.identify(tangkapan.embedding);
      if (cocok.candidates.isEmpty) {
        gagalBeruntun++;
        if (gagalBeruntun >= batasGagal) {
          await tawarkanManual(cocok.similarity, galeri.threshold);
        } else {
          tampilkanPesan(
            'Wajah tidak dikenali (kemiripan tertinggi ${(cocok.similarity * 100).round()}%, '
            'batas ${(galeri.threshold * 100).round()}%). Coba scan ulang.',
          );
        }
        return;
      }
      gagalBeruntun = 0;

      final pilihan = cocok.isAmbiguous ? await pilihSiswa(cocok) : cocok.candidates.first;
      if (pilihan == null || !mounted) return;

      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => AttendanceVerificationScreen(
            schedule: widget.schedule,
            controller: absensi,
            student: pilihan.student,
            similarity: pilihan.similarity,
            facePhoto: tangkapan.cropPng,
            detectedAt: waktu,
          ),
        ),
      );
    } catch (e) {
      tampilkanPesan('Gagal memindai wajah: $e');
    } finally {
      if (mounted) {
        setState(() {
          sedangMemindai = false;
        });
      }
    }
  }

  // MENJALANKAN KAMERA SAAT HALAMAN DIBUKA
  @override
  void initState() {
    super.initState();
    absensi.addListener(_segarkan);
    mulaiKamera();
    siapkanPengenalan();
  }

  void _segarkan() {
    if (mounted) setState(() {});
  }

  // MEMATIKAN KAMERA DAN MODEL SAAT HALAMAN DITUTUP
  @override
  void dispose() {
    cameraController?.dispose();
    detektorFoto.close();
    embedder?.close();
    absensi
      ..removeListener(_segarkan)
      ..dispose();
    super.dispose();
  }

  // RINGKASAN DATA WAJAH UNTUK HEADER
  String get statusPengenalan {
    if (galatModel != null) return galatModel!;
    if (absensi.errorMessage != null) return absensi.errorMessage!;
    final galeri = absensi.gallery;
    if (galeri == null || pipeline == null) return 'Memuat data wajah kelas...';
    final hadir = galeri.students.where((s) => s.status == AttendanceStatus.hadir).length;
    return '${galeri.students.length}/${galeri.totalStudents} siswa terdaftar wajah • $hadir hadir';
  }

  // MEMBANGUN TAMPILAN HALAMAN
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF091B2B),
      body: Stack(
        fit: StackFit.expand,
        children: [
          // PREVIEW KAMERA ASLI
          if (kameraSiap && cameraController != null)
            Center(child: CameraPreview(cameraController!))
          else
            Container(
              color: const Color(0xFF263C50),
              child: const Center(
                child: CircularProgressIndicator(color: Colors.white),
              ),
            ),

          // LAPISAN GELAP AGAR TEKS TERBACA
          Container(color: const Color(0x55101C30)),

          SafeArea(
            child: Column(
              children: [
                // HEADER HALAMAN
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 10,
                  ),
                  child: Row(
                    children: [
                      IconButton(
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(
                          Icons.arrow_back_ios_new,
                          color: Colors.white,
                        ),
                      ),
                      Expanded(
                        child: Column(
                          children: [
                            const Text(
                              'Pemindai Wajah',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 5),
                            Text(
                              statusPengenalan,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: galatModel != null || absensi.errorMessage != null
                                    ? const Color(0xFFFF8A80)
                                    : const Color(0xFF39DCA0),
                                fontSize: 9,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: ubahFlash,
                        icon: Icon(
                          flashAktif ? Icons.flash_on : Icons.bolt,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),

                // AREA BINGKAI WAJAH
                Expanded(
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 230,
                          height: 280,
                          decoration: BoxDecoration(
                            border: Border.all(
                              color: const Color(0xFF4ACBFF),
                              width: 2,
                            ),
                            borderRadius: BorderRadius.circular(30),
                          ),
                          child: Center(
                            child: Container(
                              width: 165,
                              height: 235,
                              decoration: BoxDecoration(
                                border: Border.all(
                                  color: Colors.white70,
                                  width: 1,
                                ),
                                borderRadius: BorderRadius.circular(100),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 24),
                        Text(
                          sedangMemindai
                              ? 'Mengambil gambar wajah...'
                              : 'Arahkan wajah siswa ke dalam area kamera',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Pastikan wajah terlihat jelas dan pencahayaan cukup',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.white70, fontSize: 9),
                        ),
                      ],
                    ),
                  ),
                ),

                // PANEL INFORMASI BAWAH
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(20, 18, 20, 25),
                  decoration: const BoxDecoration(
                    color: Color(0xFF091B2B),
                    borderRadius: BorderRadius.vertical(
                      top: Radius.circular(27),
                    ),
                  ),
                  child: Column(
                    children: [
                      // INFORMASI MATA PELAJARAN
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Mata Pelajaran',
                                  style: TextStyle(
                                    color: Colors.white54,
                                    fontSize: 8,
                                  ),
                                ),
                                SizedBox(height: 5),
                                Text(
                                  widget.schedule.subjectName,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Kelas',
                                  style: TextStyle(
                                    color: Colors.white54,
                                    fontSize: 8,
                                  ),
                                ),
                                SizedBox(height: 5),
                                Text(
                                  widget.schedule.className,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Guru',
                                  style: TextStyle(
                                    color: Colors.white54,
                                    fontSize: 8,
                                  ),
                                ),
                                SizedBox(height: 5),
                                Text(
                                  (context.read<AuthProvider>().teacherProfile?['full_name'] as String?) ?? '-',
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(height: 25),

                      // TOMBOL KONTROL KAMERA
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: [
                          TextButton.icon(
                            onPressed: putarKamera,
                            icon: const Icon(
                              Icons.refresh,
                              color: Colors.white70,
                            ),
                            label: const Text(
                              'Putar',
                              style: TextStyle(
                                color: Colors.white70,
                                fontSize: 10,
                              ),
                            ),
                          ),

                          // TOMBOL PEMINDAIAN
                          GestureDetector(
                            onTap: pindaiWajah,
                            child: Container(
                              width: 60,
                              height: 60,
                              decoration: BoxDecoration(
                                color: Colors.white,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: const Color(0xFF4ACBFF),
                                  width: 2,
                                ),
                              ),
                              child: Icon(
                                sedangMemindai
                                    ? Icons.hourglass_top
                                    : Icons.face_retouching_natural,
                                color: AppColors.brandBlue,
                                size: 30,
                              ),
                            ),
                          ),

                          TextButton.icon(
                            onPressed: ubahFlash,
                            icon: Icon(
                              flashAktif ? Icons.flash_on : Icons.bolt,
                              color: Colors.white70,
                            ),
                            label: const Text(
                              'Flash',
                              style: TextStyle(
                                color: Colors.white70,
                                fontSize: 10,
                              ),
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(height: 12),

                      // ABSENSI MANUAL: KEMBALI KE SESI KELAS
                      TextButton.icon(
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(
                          Icons.assignment_outlined,
                          color: Colors.white,
                        ),
                        label: const Text(
                          'Absensi Manual',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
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
}
