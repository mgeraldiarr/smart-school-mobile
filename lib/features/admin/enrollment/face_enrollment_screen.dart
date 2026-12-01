import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_colors.dart';
import '../../face_recognition/face_capture_pipeline.dart';
import '../../face_recognition/face_embedder.dart';
import '../models/admin_student.dart';
import '../providers/admin_provider.dart';
import 'camera_frame.dart';
import 'enrollment_flow.dart';
import 'enrollment_save_controller.dart';

/// Pendaftaran wajah terpandu: lurus → kiri → kanan (masing-masing difoto
/// otomatis), lalu kedip sebagai bukti wajah hidup. Mengembalikan `true`
/// lewat Navigator.pop bila data wajah tersimpan di server.
class FaceEnrollmentScreen extends StatefulWidget {
  final AdminStudent student;
  final String className;

  const FaceEnrollmentScreen({
    super.key,
    required this.student,
    required this.className,
  });

  @override
  State<FaceEnrollmentScreen> createState() => _FaceEnrollmentScreenState();
}

class _FaceEnrollmentScreenState extends State<FaceEnrollmentScreen>
    with WidgetsBindingObserver {
  static const _requiredSamples = 3;

  // Analisis langsung: cepat, dengan peluang mata terbuka untuk cek kedip.
  final _streamDetector = FaceDetector(
    options: FaceDetectorOptions(
      performanceMode: FaceDetectorMode.fast,
      enableClassification: true,
    ),
  );
  // Foto sampel: sama persis dengan prototipe yang menghasilkan batas 0,75.
  final _photoDetector = FaceDetector(
    options: FaceDetectorOptions(
      performanceMode: FaceDetectorMode.accurate,
      enableClassification: true,
    ),
  );

  late final EnrollmentSaveController _save = EnrollmentSaveController(
    save: (embeddings) =>
        context.read<AdminProvider>().enroll(widget.student.id, embeddings),
  );

  FaceEmbedder? _embedder;
  FaceCapturePipeline? _pipeline;
  List<CameraDescription> _cameras = const [];
  CameraController? _camera;
  bool _useFront = false; // Admin mengarahkan HP ke siswa: kamera belakang.
  late EnrollmentFlow _flow = EnrollmentFlow(frontCamera: _useFront);

  String? _fatalError;
  bool _opening = false; // Kamera sedang dibuka (termasuk dialog izin).
  bool _analyzing = false; // Frame sebelumnya masih diproses ML Kit.
  bool _takingSample = false;
  bool _reviewing = false; // Semua langkah selesai, menunggu Simpan.

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _save.addListener(_onSaveChanged);
    _setUp();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _save
      ..removeListener(_onSaveChanged)
      ..dispose();
    _camera?.dispose();
    _streamDetector.close();
    _photoDetector.close();
    _embedder?.close();
    super.dispose();
  }

  void _onSaveChanged() {
    if (mounted) setState(() {});
  }

  /// Saat aplikasi ke latar belakang, kamera dilepas. Saat kembali, kamera
  /// dibuka lagi dan alur diulang dari awal (sampel lama dibuang).
  ///
  /// Di layar ringkasan, sampel tetap disimpan (admin cukup menekan Simpan);
  /// kamera dibuka lagi hanya saat admin memilih Ulangi.
  ///
  /// Dialog izin kamera juga memicu inactive → resumed. Karena itu kamera
  /// tidak dibuka ulang selama [_opening] (pembukaan pertama masih berjalan).
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_fatalError != null) return;
    if (state == AppLifecycleState.inactive || state == AppLifecycleState.paused) {
      if (_opening) return; // Dialog izin kamera, bukan pindah aplikasi.
      final camera = _camera;
      _camera = null;
      camera?.dispose();
      if (mounted) setState(() {});
    } else if (state == AppLifecycleState.resumed &&
        _camera == null &&
        !_opening &&
        !_reviewing &&
        _cameras.isNotEmpty) {
      _restartFlow();
      _openCamera();
    }
  }

  Future<void> _setUp() async {
    if (defaultTargetPlatform != TargetPlatform.android &&
        defaultTargetPlatform != TargetPlatform.iOS) {
      setState(() => _fatalError = 'Pendaftaran wajah hanya bisa di HP Android/iOS.');
      return;
    }
    try {
      final embedder = await FaceEmbedder.load();
      _embedder = embedder;
      _pipeline = FaceCapturePipeline(embedder: embedder, detector: _photoDetector);
      _cameras = await availableCameras();
      if (_cameras.isEmpty) {
        setState(() => _fatalError = 'Kamera tidak ditemukan di HP ini.');
        return;
      }
      await _openCamera();
    } catch (e) {
      if (mounted) setState(() => _fatalError = 'Gagal menyiapkan pendaftaran: $e');
    }
  }

  Future<void> _openCamera() async {
    if (_opening) return;
    _opening = true;
    try {
      await _openCameraOnce();
    } finally {
      _opening = false;
    }
  }

  Future<void> _openCameraOnce() async {
    final direction = _useFront ? CameraLensDirection.front : CameraLensDirection.back;
    final description = _cameras.firstWhere(
      (c) => c.lensDirection == direction,
      orElse: () => _cameras.first,
    );
    final controller = CameraController(
      description,
      ResolutionPreset.medium,
      enableAudio: false,
      imageFormatGroup: defaultTargetPlatform == TargetPlatform.android
          ? ImageFormatGroup.nv21
          : ImageFormatGroup.bgra8888,
    );
    try {
      await controller.initialize();
    } on CameraException catch (e) {
      await controller.dispose();
      if (!mounted) return;
      setState(() {
        _fatalError = e.code.contains('AccessDenied')
            ? 'Izin kamera ditolak. Izinkan kamera di Pengaturan HP, lalu coba lagi.'
            : 'Kamera gagal dibuka: ${e.description ?? e.code}';
      });
      return;
    }
    if (!mounted) {
      await controller.dispose();
      return;
    }
    setState(() => _camera = controller);
    if (!_reviewing) await _startStream();
  }

  Future<void> _startStream() async {
    final camera = _camera;
    if (camera == null || camera.value.isStreamingImages) return;
    await camera.startImageStream((image) => _onFrame(image, camera.description));
  }

  Future<void> _stopStream() async {
    final camera = _camera;
    if (camera != null && camera.value.isStreamingImages) {
      await camera.stopImageStream();
    }
  }

  Future<void> _onFrame(CameraImage image, CameraDescription description) async {
    if (_analyzing || _takingSample || _reviewing) return;
    final input = inputImageFromCameraImage(image, description);
    if (input == null) return;

    _analyzing = true;
    try {
      final faces = await _streamDetector.processImage(input);
      if (!mounted || _takingSample || _reviewing) return;
      final signal = _flow.onReading(faceReadingFrom(faces, image, description));
      setState(() {});
      if (signal == FlowSignal.capture) {
        await _takeSample();
      } else if (signal == FlowSignal.livenessPassed) {
        await _stopStream();
        if (mounted) setState(() => _reviewing = true);
      }
    } catch (_) {
      // Satu frame gagal dianalisis: lewati, frame berikutnya dicoba lagi.
    } finally {
      _analyzing = false;
    }
  }

  /// Hentikan stream, ambil foto penuh, lalu proses dengan pipeline yang sama
  /// seperti scan guru. Stream dijalankan lagi setelahnya.
  Future<void> _takeSample() async {
    final camera = _camera, pipeline = _pipeline;
    if (camera == null || pipeline == null) return;
    setState(() => _takingSample = true);
    try {
      await _stopStream();
      final photo = await camera.takePicture();
      final result = await pipeline.fromPhoto(photo, requireSingleFace: true);
      final capture = result.capture;
      if (capture == null) {
        _flow.onSampleRejected();
        _toast(switch (result.failure) {
          CaptureFailure.multipleFaces => 'Ada lebih dari satu wajah. Pastikan hanya siswa di kamera.',
          CaptureFailure.unreadable => 'Foto tidak bisa dibaca. Coba lagi.',
          _ => 'Wajah tidak terlihat jelas. Coba lagi.',
        });
      } else {
        _save.addSample(capture.embedding, capture.cropPng);
        _flow.onSampleAccepted();
        if (_save.samples.length == _requiredSamples &&
            !samplesConsistent([for (final s in _save.samples) s.embedding])) {
          _restartFlow();
          _toast('Wajah berubah di tengah pendaftaran, ulangi dari awal.');
        }
      }
    } catch (e) {
      _flow.onSampleRejected();
      _toast('Gagal mengambil foto: $e');
    } finally {
      if (mounted) {
        setState(() => _takingSample = false);
        if (!_reviewing) await _startStream();
      }
    }
  }

  void _restartFlow() {
    _save.clear();
    _flow = EnrollmentFlow(frontCamera: _useFront);
  }

  Future<void> _switchCamera() async {
    if (_takingSample || _cameras.length < 2) return;
    await _stopStream();
    final old = _camera;
    setState(() {
      _camera = null;
      _useFront = !_useFront;
      _restartFlow();
    });
    await old?.dispose();
    await _openCamera();
  }

  Future<void> _retake() async {
    setState(() {
      _reviewing = false;
      _restartFlow();
    });
    // Kamera mungkin sudah dilepas saat aplikasi sempat ke latar belakang.
    if (_camera == null) {
      await _openCamera();
    } else {
      await _startStream();
    }
  }

  Future<void> _submit() async {
    final ok = await _save.submit();
    if (!mounted) return;
    if (ok) {
      _toast('Wajah ${widget.student.fullName} berhasil didaftarkan.');
      Navigator.of(context).pop(true);
    } else {
      _toast(context.read<AdminProvider>().errorMessage ?? 'Gagal menyimpan. Coba lagi.');
    }
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message), behavior: SnackBarBehavior.floating));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        iconTheme: const IconThemeData(color: Colors.white),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.student.fullName,
              style: GoogleFonts.poppins(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w600),
            ),
            Text(
              'Kelas ${widget.className} · NIS ${widget.student.nis}',
              style: GoogleFonts.poppins(color: Colors.white70, fontSize: 12),
            ),
          ],
        ),
        actions: [
          if (!_reviewing && _fatalError == null && _cameras.length > 1)
            IconButton(
              tooltip: 'Ganti kamera',
              onPressed: _takingSample ? null : _switchCamera,
              icon: const Icon(Icons.cameraswitch_outlined),
            ),
        ],
      ),
      body: _fatalError != null
          ? _buildError(_fatalError!)
          : _reviewing
              ? _buildReview()
              : _buildCapture(),
    );
  }

  Widget _buildError(String message) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.no_photography_outlined, color: Colors.white70, size: 48),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(color: Colors.white, fontSize: 14),
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Kembali'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCapture() {
    final camera = _camera;
    return Column(
      children: [
        Expanded(
          child: camera == null || !camera.value.isInitialized
              ? const Center(child: CircularProgressIndicator(color: Colors.white))
              : Center(
                  child: AspectRatio(
                    aspectRatio: 1 / camera.value.aspectRatio,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        CameraPreview(camera),
                        CustomPaint(painter: _OvalGuidePainter()),
                        if (_takingSample)
                          const ColoredBox(
                            color: Colors.black38,
                            child: Center(child: CircularProgressIndicator(color: Colors.white)),
                          ),
                      ],
                    ),
                  ),
                ),
        ),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 28),
          color: AppColors.surface,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _flow.instruction,
                textAlign: TextAlign.center,
                style: GoogleFonts.poppins(fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.textDark),
              ),
              const SizedBox(height: 6),
              Text(
                _flow.warning ?? ' ',
                textAlign: TextAlign.center,
                style: GoogleFonts.poppins(fontSize: 13, color: AppColors.warningOrange),
              ),
              const SizedBox(height: 14),
              _StepDots(current: _flow.step),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildReview() {
    return Container(
      color: AppColors.surface,
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          const Icon(Icons.verified_user_outlined, color: AppColors.successGreen, size: 48),
          const SizedBox(height: 8),
          Text(
            'Wajah siap disimpan',
            style: GoogleFonts.poppins(fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.textDark),
          ),
          Text(
            'Pastikan ketiga foto adalah ${widget.student.fullName}.',
            textAlign: TextAlign.center,
            style: GoogleFonts.poppins(fontSize: 13, color: AppColors.textMuted),
          ),
          const SizedBox(height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (final (i, sample) in _save.samples.indexed)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Column(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Image.memory(sample.cropPng, width: 88, height: 88, fit: BoxFit.cover),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        const ['Lurus', 'Kiri', 'Kanan'][i],
                        style: GoogleFonts.poppins(fontSize: 12, color: AppColors.textMuted),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          const Spacer(),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: _save.isSaving ? null : _submit,
              child: _save.isSaving
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  : Text(_save.canRetry ? 'Coba simpan lagi' : 'Simpan'),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton(
              onPressed: _save.isSaving ? null : _retake,
              child: const Text('Ulangi dari awal'),
            ),
          ),
        ],
      ),
    );
  }
}

/// Titik progres: lurus, kiri, kanan, kedip.
class _StepDots extends StatelessWidget {
  final EnrollmentStep current;

  const _StepDots({required this.current});

  @override
  Widget build(BuildContext context) {
    const steps = [
      EnrollmentStep.straight,
      EnrollmentStep.left,
      EnrollmentStep.right,
      EnrollmentStep.blink,
    ];
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (final step in steps)
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 4),
            width: step == current ? 22 : 10,
            height: 10,
            decoration: BoxDecoration(
              color: step.index < current.index
                  ? AppColors.successGreen
                  : step == current
                      ? AppColors.primary
                      : AppColors.softBorder,
              borderRadius: BorderRadius.circular(5),
            ),
          ),
      ],
    );
  }
}

/// Bingkai oval di tengah pratinjau sebagai panduan posisi wajah.
class _OvalGuidePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final oval = Rect.fromCenter(
      center: size.center(Offset.zero),
      width: size.width * 0.62,
      height: size.height * 0.62,
    );
    final shade = Path()
      ..addRect(Offset.zero & size)
      ..addOval(oval)
      ..fillType = PathFillType.evenOdd;
    canvas.drawPath(shade, Paint()..color = Colors.black45);
    canvas.drawOval(
      oval,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
