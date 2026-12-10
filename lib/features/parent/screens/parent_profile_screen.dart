import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/services/profile_photo_controller.dart';
import '../../../core/widgets/change_password_dialog.dart';
import '../../../core/utils/name_utils.dart';
import '../../../core/widgets/logout_confirm_dialog.dart';
import '../../../core/widgets/profile_avatar.dart';
import '../../../core/widgets/profile_photo_picker.dart';
import '../../auth/providers/auth_provider.dart';
import '../../auth/screens/login_screen.dart';
import '../../notifications/providers/notification_provider.dart';
import '../../questions/providers/question_provider.dart';
import '../models/parent_profile.dart';
import '../providers/parent_provider.dart';

const _headerGradient = [AppColors.gradientStart, AppColors.gradientEnd];
const _cardBorder = AppColors.border;
const _tintBlue = AppColors.brandTint;
const _dividerColor = AppColors.border;
const _logoutRed = AppColors.dangerText;

/// Tab Profil wali murid: identitas, anak terhubung, dan pengaturan akun.
class ParentProfileScreen extends StatefulWidget {
  const ParentProfileScreen({super.key});

  @override
  State<ParentProfileScreen> createState() => _ParentProfileScreenState();
}

class _ParentProfileScreenState extends State<ParentProfileScreen> {
  ProfilePhotoController? _photo;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Controller dibuat ulang hanya bila akun yang login berganti.
    final userData = context.read<AuthProvider>().userData;
    final accountKey = ParentProfile.fromUserData(userData).accountKey;
    final ownerKey = 'parent_$accountKey';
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

  void _showSnackBar(String message, {Color? color}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message, style: GoogleFonts.poppins()),
        backgroundColor: color,
      ),
    );
  }

  /// Nama dan email wali dikelola admin sekolah di web.
  void _editProfile() {
    _showSnackBar(
      'Data profil diubah oleh admin sekolah. Hubungi admin bila ada yang salah.',
      color: AppColors.brandBlue,
    );
  }

  Future<void> _changePassword() async {
    final changed = await showChangePasswordDialog(context);
    if (!changed || !mounted) return;

    _showSnackBar(
      'Kata sandi berhasil diperbarui.',
      color: AppColors.successGreen,
    );
  }

  Future<void> _confirmLogout() async {
    final confirmed = await showLogoutConfirmDialog(
      context,
      message: 'Anda perlu masuk kembali untuk melihat data anak.',
    );
    if (!confirmed || !mounted) return;

    final navigator = Navigator.of(context);
    final parent = context.read<ParentProvider>();
    final notifications = context.read<NotificationProvider>();
    final questions = context.read<QuestionProvider>();
    await context.read<AuthProvider>().logout();
    parent.clear();
    notifications.clear();
    questions.clear();
    navigator.pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (_) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final userData = context.watch<AuthProvider>().userData;
    final profile = ParentProfile.fromUserData(userData);
    final student = profile.student;
    final photo = _photo!;

    return ListView(
      padding: EdgeInsets.zero,
      children: [
        // Hanya header yang dibangun ulang saat foto berubah.
        ListenableBuilder(
          listenable: photo,
          builder: (context, _) => _ProfileHeader(
            profile: profile,
            avatar: ProfileAvatar(
              initials: nameInitials(profile.fullName, fallback: 'W'),
              photoUrl: photo.photoUrl,
              isLoading: photo.isBusy,
              onTap: () => showChangeProfilePhotoFlow(context, photo),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
          child: Column(
            children: [
              _IdentityCard(profile: profile),
              // Semua anak yang tertaut; akun lama tanpa daftar anak memakai anak login.
              for (final child in profile.children.isNotEmpty ? profile.children : [?student]) ...[
                const SizedBox(height: 18),
                _LinkedStudentCard(student: child),
              ],
              const SizedBox(height: 18),
              _ActionList(
                onEditProfile: _editProfile,
                onChangePassword: _changePassword,
                onLogout: _confirmLogout,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ProfileHeader extends StatelessWidget {
  final ParentProfile profile;
  final Widget avatar;

  const _ProfileHeader({required this.profile, required this.avatar});

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.paddingOf(context).top;
    final studentName = profile.student?.fullName;

    return Container(
      padding: EdgeInsets.fromLTRB(20, topInset + 14, 20, 30),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: _headerGradient,
        ),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(32)),
      ),
      child: Column(
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              'Profil',
              style: GoogleFonts.poppins(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
          ),
          const SizedBox(height: 16),
          avatar,
          const SizedBox(height: 14),
          Text(
            profile.fullName,
            textAlign: TextAlign.center,
            style: GoogleFonts.poppins(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
          ),
          Text(
            studentName == null ? 'Wali Murid' : 'Wali Murid • $studentName',
            textAlign: TextAlign.center,
            style: GoogleFonts.poppins(
              fontSize: 11.5,
              color: Colors.white.withValues(alpha: 0.8),
            ),
          ),
        ],
      ),
    );
  }
}

class _IdentityCard extends StatelessWidget {
  final ParentProfile profile;

  const _IdentityCard({required this.profile});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _cardBorder),
      ),
      child: Column(
        children: [
          _IdentityRow(
            icon: Icons.person_outline_rounded,
            label: 'Nama',
            value: profile.fullName,
          ),
          const Divider(height: 1, color: _dividerColor),
          _IdentityRow(
            icon: Icons.mail_outline_rounded,
            label: 'Email',
            value: profile.email,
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
                    fontSize: 10.5,
                    color: AppColors.textMuted,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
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

class _LinkedStudentCard extends StatelessWidget {
  final LinkedStudent student;

  const _LinkedStudentCard({required this.student});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: _headerGradient,
        ),
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: _headerGradient.first.withValues(alpha: 0.22),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 54,
            height: 54,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.92),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              nameInitials(student.fullName),
              style: GoogleFonts.poppins(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: AppColors.brandBlue,
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'ANAK TERHUBUNG',
                  style: GoogleFonts.poppins(
                    fontSize: 9,
                    letterSpacing: 0.6,
                    color: Colors.white.withValues(alpha: 0.75),
                  ),
                ),
                Text(
                  student.fullName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.poppins(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
                Text(
                  'Kelas ${student.className} • NIS ${student.nis}',
                  style: GoogleFonts.poppins(
                    fontSize: 11,
                    color: Colors.white.withValues(alpha: 0.82),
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

class _ActionList extends StatelessWidget {
  final VoidCallback onEditProfile;
  final VoidCallback onChangePassword;
  final VoidCallback onLogout;

  const _ActionList({
    required this.onEditProfile,
    required this.onChangePassword,
    required this.onLogout,
  });

  @override
  Widget build(BuildContext context) {
    const divider = Divider(
      height: 1,
      indent: 16,
      endIndent: 16,
      color: _dividerColor,
    );

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _cardBorder),
      ),
      child: Column(
        children: [
          _ActionTile(
            icon: Icons.edit_outlined,
            title: 'Edit Profil',
            onTap: onEditProfile,
          ),
          divider,
          _ActionTile(
            icon: Icons.lock_outline_rounded,
            title: 'Ubah Kata Sandi',
            onTap: onChangePassword,
          ),
          divider,
          _ActionTile(
            icon: Icons.logout_rounded,
            title: 'Keluar',
            onTap: onLogout,
            isDestructive: true,
          ),
        ],
      ),
    );
  }
}

class _ActionTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final VoidCallback onTap;
  final bool isDestructive;

  const _ActionTile({
    required this.icon,
    required this.title,
    required this.onTap,
    this.isDestructive = false,
  });

  @override
  Widget build(BuildContext context) {
    final color = isDestructive ? _logoutRed : AppColors.brandBlue;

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
                color: isDestructive ? AppColors.dangerTint : _tintBlue,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: color, size: 20),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                title,
                style: GoogleFonts.poppins(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: isDestructive ? _logoutRed : AppColors.textDark,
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
