import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_colors.dart';
import '../enrollment/face_enrollment_screen.dart';
import '../models/admin_class_summary.dart';
import '../models/admin_student.dart';
import '../providers/admin_provider.dart';
import '../widgets/admin_state_views.dart';

/// Daftar siswa satu kelas beserta status wajahnya.
class AdminStudentListScreen extends StatefulWidget {
  final AdminClassSummary schoolClass;

  const AdminStudentListScreen({super.key, required this.schoolClass});

  @override
  State<AdminStudentListScreen> createState() => _AdminStudentListScreenState();
}

class _AdminStudentListScreenState extends State<AdminStudentListScreen> {
  static const _searchDelay = Duration(milliseconds: 400);

  final _searchController = TextEditingController();
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _refresh());
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _refresh() => context.read<AdminProvider>().loadStudents(
        widget.schoolClass.id,
        search: _searchController.text,
      );

  void _onSearchChanged(String _) {
    _debounce?.cancel();
    _debounce = Timer(_searchDelay, _refresh);
  }

  void _toast(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
    );
  }

  /// Membuka layar pendaftaran wajah. Setelah tersimpan, admin bisa langsung
  /// lanjut ke siswa berikutnya yang belum terdaftar.
  Future<void> _enroll(AdminStudent student) async {
    final admin = context.read<AdminProvider>();
    final navigator = Navigator.of(context);
    AdminStudent? current = student;
    while (current != null && mounted) {
      final next = admin.nextUnenrolled(current.id);
      final result = await navigator.push<EnrollmentResult>(
        MaterialPageRoute(
          builder: (_) => FaceEnrollmentScreen(
            student: current!,
            className: widget.schoolClass.name,
            nextStudentName: next?.fullName,
          ),
        ),
      );
      if (result == null || !mounted) return;
      await _refresh();
      current = result == EnrollmentResult.savedContinue ? next : null;
    }
  }

  Future<void> _showEnrolledOptions(AdminStudent student) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text(
                student.fullName,
                style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
              ),
              subtitle: Text('NIS ${student.nis}'),
            ),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.restart_alt, color: AppColors.primary),
              title: const Text('Daftar ulang'),
              subtitle: const Text('Data wajah lama akan ditimpa'),
              onTap: () => Navigator.pop(ctx, 'reenroll'),
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline, color: AppColors.dangerRed),
              title: const Text('Hapus data wajah'),
              onTap: () => Navigator.pop(ctx, 'delete'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || action == null) return;

    if (action == 'reenroll') {
      final ok = await _confirm(
        'Daftar ulang wajah?',
        'Data wajah ${student.fullName} yang lama akan diganti dengan yang baru.',
        'Daftar ulang',
      );
      if (ok) await _enroll(student);
    } else {
      final ok = await _confirm(
        'Hapus data wajah?',
        '${student.fullName} tidak bisa presensi dengan wajah sampai didaftarkan lagi.',
        'Hapus',
        danger: true,
      );
      if (ok) await _delete(student);
    }
  }

  Future<void> _delete(AdminStudent student) async {
    final admin = context.read<AdminProvider>();
    final ok = await admin.deleteEnrollment(student.id);
    if (!mounted) return;
    _toast(ok ? 'Data wajah ${student.fullName} dihapus.' : admin.errorMessage ?? 'Gagal menghapus.');
    if (ok) _refresh();
  }

  Future<bool> _confirm(String title, String message, String action, {bool danger = false}) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title, style: GoogleFonts.poppins(fontWeight: FontWeight.w700, fontSize: 17)),
        content: Text(message, style: GoogleFonts.poppins(fontSize: 13)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(
              action,
              style: TextStyle(
                color: danger ? AppColors.dangerRed : AppColors.primary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  @override
  Widget build(BuildContext context) {
    final admin = context.watch<AdminProvider>();
    final searching = _searchController.text.trim().isNotEmpty;

    return Scaffold(
      backgroundColor: AppColors.pageBackground,
      appBar: AppBar(
        title: Text(
          'Kelas ${widget.schoolClass.name}',
          style: GoogleFonts.poppins(fontSize: 18, fontWeight: FontWeight.w700),
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: TextField(
              controller: _searchController,
              onChanged: _onSearchChanged,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: 'Cari nama atau NIS',
                prefixIcon: const Icon(Icons.search),
                filled: true,
                fillColor: AppColors.surface,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: _refresh,
              child: AdminStateView(
                isLoading: admin.isLoading && admin.students.isEmpty,
                errorMessage: admin.students.isEmpty ? admin.errorMessage : null,
                isEmpty: admin.students.isEmpty,
                emptyMessage: searching
                    ? 'Tidak ada siswa yang cocok dengan pencarian.'
                    : 'Belum ada siswa aktif di kelas ini.',
                onRetry: _refresh,
                child: ListView.separated(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(16),
                  itemCount: admin.students.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (_, i) {
                    final student = admin.students[i];
                    return _StudentTile(
                      student: student,
                      onTap: () => student.faceEnrolled
                          ? _showEnrolledOptions(student)
                          : _enroll(student),
                    );
                  },
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StudentTile extends StatelessWidget {
  final AdminStudent student;
  final VoidCallback onTap;

  const _StudentTile({required this.student, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final enrolledAt = student.faceEnrolledAt;
    final status = student.faceEnrolled
        ? 'Terdaftar${enrolledAt == null ? '' : ' ${DateFormat('d MMM yyyy', 'id_ID').format(enrolledAt.toLocal())}'}'
        : 'Belum terdaftar';
    final color = student.faceEnrolled ? AppColors.successGreen : AppColors.warningOrange;

    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(14),
      child: ListTile(
        onTap: onTap,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: Text(
          student.fullName,
          style: GoogleFonts.poppins(fontSize: 14, fontWeight: FontWeight.w600),
        ),
        // Status di bawah nama, supaya nama panjang tidak terjepit di HP kecil.
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'NIS ${student.nis}',
              style: GoogleFonts.poppins(fontSize: 12, color: AppColors.textMuted),
            ),
            Text(status, style: GoogleFonts.poppins(fontSize: 12, color: color)),
          ],
        ),
        trailing: Icon(
          student.faceEnrolled ? Icons.check_circle : Icons.radio_button_unchecked,
          color: color,
          size: 20,
        ),
      ),
    );
  }
}
