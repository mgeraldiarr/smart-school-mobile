import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/services/profile_photo_controller.dart';
import '../../../core/utils/name_utils.dart';
import '../../../core/widgets/change_password_dialog.dart';
import '../../../core/widgets/logout_confirm_dialog.dart';
import '../../../core/widgets/profile_avatar.dart';
import '../../../core/widgets/profile_photo_picker.dart';
import '../../auth/providers/auth_provider.dart';
import '../../auth/screens/login_screen.dart';
import '../../notifications/providers/notification_provider.dart';
import '../../questions/providers/question_provider.dart';
import '../providers/grade_provider.dart';
import '../providers/teacher_provider.dart';

class TeacherProfileScreen extends StatefulWidget {
  const TeacherProfileScreen({super.key});

  @override
  State<TeacherProfileScreen> createState() => _TeacherProfileScreenState();
}

class _TeacherProfileScreenState extends State<TeacherProfileScreen> {
  ProfilePhotoController? _photo;

  @override
  void initState() {
    super.initState();
    // Wali kelas, kelas diampu, dan jam/minggu diatur admin di web.
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => context.read<TeacherProvider>().loadProfileSummary(),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Controller dibuat ulang hanya bila akun guru yang login berganti.
    final profile = context.read<AuthProvider>().teacherProfile;
    final id = profile?['id'] ?? profile?['nuptk'] ?? 'default';
    final ownerKey = 'teacher_$id';
    if (_photo?.ownerKey != ownerKey) {
      _photo?.dispose();
      final auth = context.read<AuthProvider>();
      _photo = ProfilePhotoController(
        ownerKey: ownerKey,
        initialPhotoUrl: auth.photoUrl,
        onChanged: auth.updatePhotoUrl,
      );
    }
  }

  @override
  void dispose() {
    _photo?.dispose();
    super.dispose();
  }

  // Format 18 digit NUPTK/NIP menjadi "19870512 201203 1 004" seperti desain Figma
  static String _formatNip(String raw) {
    final digits = raw.replaceAll(RegExp(r'\s+'), '');
    if (digits.length == 18) {
      return '${digits.substring(0, 8)} ${digits.substring(8, 14)} '
          '${digits.substring(14, 15)} ${digits.substring(15)}';
    }
    return raw;
  }

  Future<void> _handleLogout(BuildContext context) async {
    final confirmed = await showLogoutConfirmDialog(
      context,
      message: 'Anda perlu masuk kembali untuk mengelola jadwal dan nilai.',
    );
    if (!confirmed || !context.mounted) return;

    final navigator = Navigator.of(context);
    final teacher = context.read<TeacherProvider>();
    final grades = context.read<GradeProvider>();
    final notifications = context.read<NotificationProvider>();
    final questions = context.read<QuestionProvider>();
    await context.read<AuthProvider>().logout();
    teacher.clear();
    grades.clear();
    notifications.clear();
    questions.clear();
    navigator.pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (_) => false,
    );
  }

  /// Nama, email, dan bidang studi dikelola admin sekolah di web, supaya data
  /// di aplikasi selalu sama dengan data sekolah.
  void _showEditProfileInfo() {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Data profil diubah oleh admin sekolah. Hubungi admin bila ada yang salah.',
          style: GoogleFonts.poppins(fontWeight: FontWeight.w500),
        ),
        backgroundColor: AppColors.brandBlue,
      ),
    );
  }

  Future<void> _showChangePasswordDialog() async {
    final changed = await showChangePasswordDialog(context);
    if (!changed || !mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Kata sandi berhasil diperbarui.',
          style: GoogleFonts.poppins(fontWeight: FontWeight.w500),
        ),
        backgroundColor: AppColors.successGreen,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final teacher = context.watch<TeacherProvider>();
    final profile = auth.teacherProfile;
    final userMap = auth.userData?['user'] as Map<String, dynamic>?;

    final fullName = (profile?['full_name'] as String?) ?? '-';
    final formattedNip = _formatNip((profile?['nuptk'] as String?) ?? '-');
    final email =
        (userMap?['email'] as String?) ??
        (auth.userData?['email'] as String?) ??
        '-';

    final summary = teacher.profileSummary;
    final subjectName = summary.subjectLabel;

    return RefreshIndicator(
      onRefresh: teacher.loadProfileSummary,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.zero,
        children: [
          _buildHeader(
            context: context,
            fullName: fullName,
            subjectName: subjectName,
            homeroomClass: summary.homeroomClass,
            photo: _photo!,
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
            child: Column(
              children: [
                _buildIdentityCard(
                  nip: formattedNip,
                  email: email,
                  subjectName: subjectName,
                ),
                const SizedBox(height: 16),
                _buildStatsRow(
                  classCount: summary.classes.length,
                  lessonsPerWeek: summary.lessonsPerWeek,
                  homeroomClass: summary.homeroomClass,
                ),
                if (summary.classes.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(
                    'Mengajar di kelas ${summary.classes.join(', ')}',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.poppins(fontSize: 12, color: AppColors.textMuted),
                  ),
                ],
                const SizedBox(height: 16),
                _buildActionsCard(
                  context: context,
                  onEditProfile: _showEditProfileInfo,
                  onChangePassword: _showChangePasswordDialog,
                  onLogout: () => _handleLogout(context),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader({
    required BuildContext context,
    required String fullName,
    required String subjectName,
    required String? homeroomClass,
    required ProfilePhotoController photo,
  }) {
    final topInset = MediaQuery.paddingOf(context).top;

    return Container(
      padding: EdgeInsets.fromLTRB(20, topInset + 16, 20, 28),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.gradientStart, AppColors.gradientEnd],
        ),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
      ),
      child: Column(
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              'Profil Guru',
              style: GoogleFonts.poppins(
                fontSize: 21,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
          ),
          const SizedBox(height: 20),
          // Hanya avatar yang dibangun ulang saat foto berubah.
          ListenableBuilder(
            listenable: photo,
            builder: (context, _) => ProfileAvatar(
              size: 94,
              initials: nameInitials(fullName, fallback: 'G'),
              photoUrl: photo.photoUrl,
              isLoading: photo.isBusy,
              onTap: () => showChangeProfilePhotoFlow(context, photo),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            fullName,
            textAlign: TextAlign.center,
            style: GoogleFonts.poppins(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            homeroomClass == null
                ? 'Guru $subjectName'
                : 'Guru $subjectName • Wali Kelas $homeroomClass',
            textAlign: TextAlign.center,
            style: GoogleFonts.poppins(
              fontSize: 12,
              color: Colors.white.withValues(alpha: 0.85),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildIdentityCard({
    required String nip,
    required String email,
    required String subjectName,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: [
          _IdentityRow(
            icon: Icons.person_outline_rounded,
            label: 'NIP',
            value: nip,
          ),
          const Divider(height: 1, color: AppColors.border),
          _IdentityRow(
            icon: Icons.mail_outline_rounded,
            label: 'Email',
            value: email,
          ),
          const Divider(height: 1, color: AppColors.border),
          _IdentityRow(
            icon: Icons.school_outlined,
            label: 'Bidang Studi',
            value: subjectName,
          ),
        ],
      ),
    );
  }

  Widget _buildStatsRow({
    required int classCount,
    required int lessonsPerWeek,
    required String? homeroomClass,
  }) {
    return Row(
      children: [
        Expanded(
          child: _ProfileStatCard(
            icon: Icons.groups_outlined,
            value: '$classCount',
            label: 'Kelas Diampu',
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _ProfileStatCard(
            icon: Icons.menu_book_outlined,
            value: '$lessonsPerWeek',
            label: 'Jam / Minggu',
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _ProfileStatCard(
            icon: Icons.calendar_today_outlined,
            value: homeroomClass ?? '-',
            label: 'Wali Kelas',
          ),
        ),
      ],
    );
  }

  Widget _buildActionsCard({
    required BuildContext context,
    required VoidCallback onEditProfile,
    required VoidCallback onChangePassword,
    required VoidCallback onLogout,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: [
          _ProfileActionTile(
            icon: Icons.edit_outlined,
            iconColor: AppColors.brandBlue,
            iconBackground: AppColors.brandTint,
            title: 'Edit Profil',
            titleColor: AppColors.textDark,
            onTap: onEditProfile,
          ),
          const Divider(
            height: 1,
            indent: 16,
            endIndent: 16,
            color: AppColors.border,
          ),
          _ProfileActionTile(
            icon: Icons.lock_outline_rounded,
            iconColor: AppColors.brandBlue,
            iconBackground: AppColors.brandTint,
            title: 'Ubah Kata Sandi',
            titleColor: AppColors.textDark,
            onTap: onChangePassword,
          ),
          const Divider(
            height: 1,
            indent: 16,
            endIndent: 16,
            color: AppColors.border,
          ),
          _ProfileActionTile(
            icon: Icons.logout_rounded,
            iconColor: AppColors.dangerText,
            iconBackground: AppColors.dangerTint,
            title: 'Keluar',
            titleColor: AppColors.dangerText,
            onTap: onLogout,
          ),
        ],
      ),
    );
  }
}

class _IdentityRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const _IdentityRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Row(
        children: [
          Icon(icon, color: AppColors.brandBlue, size: 22),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: GoogleFonts.poppins(
                    fontSize: 11,
                    color: AppColors.textMuted,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: GoogleFonts.poppins(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textDark,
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

class _ProfileStatCard extends StatelessWidget {
  final IconData icon;
  final String value;
  final String label;

  const _ProfileStatCard({
    required this.icon,
    required this.value,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: AppColors.brandTint,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: AppColors.brandBlue, size: 20),
          ),
          const SizedBox(height: 10),
          Text(
            value,
            style: GoogleFonts.poppins(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: AppColors.brandBlue,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            textAlign: TextAlign.center,
            style: GoogleFonts.poppins(
              fontSize: 10,
              color: AppColors.textMuted,
            ),
          ),
        ],
      ),
    );
  }
}

class _ProfileActionTile extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final Color iconBackground;
  final String title;
  final Color titleColor;
  final VoidCallback onTap;

  const _ProfileActionTile({
    required this.icon,
    required this.iconColor,
    required this.iconBackground,
    required this.title,
    required this.titleColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: iconBackground,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: iconColor, size: 20),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                title,
                style: GoogleFonts.poppins(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: titleColor,
                ),
              ),
            ),
            const Icon(
              Icons.chevron_right_rounded,
              color: AppColors.textFaint,
              size: 22,
            ),
          ],
        ),
      ),
    );
  }
}
