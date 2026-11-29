import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/widgets/logout_confirm_dialog.dart';
import '../../auth/providers/auth_provider.dart';
import '../../auth/screens/login_screen.dart';
import '../models/admin_class_summary.dart';
import '../providers/admin_provider.dart';
import '../widgets/admin_state_views.dart';
import 'admin_student_list_screen.dart';

/// Beranda admin: daftar kelas beserta progres pendaftaran wajah.
/// Admin di aplikasi hanya mendaftarkan wajah; urusan lain lewat web admin.
class AdminHomeScreen extends StatefulWidget {
  const AdminHomeScreen({super.key});

  @override
  State<AdminHomeScreen> createState() => _AdminHomeScreenState();
}

class _AdminHomeScreenState extends State<AdminHomeScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _refresh());
  }

  Future<void> _refresh() => context.read<AdminProvider>().loadClasses();

  Future<void> _logout() async {
    final confirmed = await showLogoutConfirmDialog(context);
    if (!confirmed || !mounted) return;

    final navigator = Navigator.of(context);
    await context.read<AuthProvider>().logout();
    navigator.pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (_) => false,
    );
  }

  Future<void> _openClass(AdminClassSummary schoolClass) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => AdminStudentListScreen(schoolClass: schoolClass),
      ),
    );
    if (mounted) _refresh(); // Progres berubah setelah mendaftarkan wajah.
  }

  @override
  Widget build(BuildContext context) {
    final admin = context.watch<AdminProvider>();

    return Scaffold(
      backgroundColor: AppColors.pageBackground,
      appBar: AppBar(
        title: Text(
          'Pendaftaran Wajah',
          style: GoogleFonts.poppins(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: AppColors.textDark,
          ),
        ),
        actions: [
          TextButton.icon(
            onPressed: _logout,
            icon: const Icon(Icons.logout, color: AppColors.dangerRed, size: 20),
            label: Text(
              'Keluar',
              style: GoogleFonts.poppins(color: AppColors.dangerRed),
            ),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: AdminStateView(
          isLoading: admin.isLoading && admin.classes.isEmpty,
          errorMessage: admin.classes.isEmpty ? admin.errorMessage : null,
          isEmpty: admin.classes.isEmpty,
          emptyMessage: 'Belum ada kelas. Tambahkan kelas lewat web admin.',
          onRetry: _refresh,
          child: ListView.separated(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(16),
            itemCount: admin.classes.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (_, i) => _ClassCard(
              schoolClass: admin.classes[i],
              onTap: () => _openClass(admin.classes[i]),
            ),
          ),
        ),
      ),
    );
  }
}

class _ClassCard extends StatelessWidget {
  final AdminClassSummary schoolClass;
  final VoidCallback onTap;

  const _ClassCard({required this.schoolClass, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final done = schoolClass.totalStudents > 0 &&
        schoolClass.faceEnrolled >= schoolClass.totalStudents;

    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Kelas ${schoolClass.name}',
                      style: GoogleFonts.poppins(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textDark,
                      ),
                    ),
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: LinearProgressIndicator(
                        value: schoolClass.progress,
                        minHeight: 8,
                        backgroundColor: AppColors.softBorder,
                        color: done ? AppColors.successGreen : AppColors.primary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${schoolClass.faceEnrolled}/${schoolClass.totalStudents} siswa terdaftar',
                      style: GoogleFonts.poppins(
                        fontSize: 12,
                        color: AppColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              const Icon(Icons.chevron_right, color: AppColors.textMuted),
            ],
          ),
        ),
      ),
    );
  }
}
