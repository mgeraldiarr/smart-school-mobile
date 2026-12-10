import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_colors.dart';
import '../providers/auth_provider.dart';
import '../start_destination.dart';

/// Wajib ganti sandi awal dari sekolah sebelum memakai aplikasi. Server juga
/// menolak fitur lain selama sandi belum diganti (kontrak API §2).
class ForceChangePasswordScreen extends StatefulWidget {
  const ForceChangePasswordScreen({super.key});

  @override
  State<ForceChangePasswordScreen> createState() => _ForceChangePasswordScreenState();
}

class _ForceChangePasswordScreenState extends State<ForceChangePasswordScreen> {
  static const _minLength = 8;

  final _formKey = GlobalKey<FormState>();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _obscure = true;

  @override
  void dispose() {
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final auth = context.read<AuthProvider>();
    if (auth.isLoading || !_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    final ok = await auth.setFirstPassword(_password.text);
    if (ok) _goToStart(auth);
  }

  Future<void> _logout() async {
    final auth = context.read<AuthProvider>();
    if (auth.isLoading) return;
    await auth.logout();
    _goToStart(auth);
  }

  void _goToStart(AuthProvider auth) {
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => screenFor(startDestinationOf(auth))),
    );
  }

  InputDecoration _decoration(String label) => InputDecoration(
    labelText: label,
    labelStyle: GoogleFonts.poppins(fontSize: 13.5),
    prefixIcon: const Icon(Icons.lock_outline_rounded),
    filled: true,
    fillColor: AppColors.surface,
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
  );

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();

    return Scaffold(
      backgroundColor: AppColors.pageBackground,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Center(
                    child: CircleAvatar(
                      radius: 36,
                      backgroundColor: AppColors.brandTint,
                      child: Icon(Icons.lock_reset_rounded, size: 36, color: AppColors.brandBlue),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    'Buat kata sandi baru',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.poppins(fontSize: 20, fontWeight: FontWeight.w700, color: AppColors.textDark),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Anda masih memakai kata sandi awal dari sekolah. Ganti dulu agar akun hanya bisa dibuka oleh Anda.',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.poppins(fontSize: 13, color: AppColors.textMuted, height: 1.5),
                  ),
                  const SizedBox(height: 28),
                  TextFormField(
                    controller: _password,
                    obscureText: _obscure,
                    textInputAction: TextInputAction.next,
                    decoration: _decoration('Kata sandi baru').copyWith(
                      helperText: 'Minimal $_minLength karakter.',
                      suffixIcon: IconButton(
                        tooltip: _obscure ? 'Tampilkan kata sandi' : 'Sembunyikan kata sandi',
                        icon: Icon(_obscure ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                        onPressed: () => setState(() => _obscure = !_obscure),
                      ),
                    ),
                    validator: (v) => (v ?? '').length < _minLength ? 'Minimal $_minLength karakter.' : null,
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _confirm,
                    obscureText: _obscure,
                    textInputAction: TextInputAction.done,
                    onFieldSubmitted: (_) => _submit(),
                    decoration: _decoration('Ulangi kata sandi baru'),
                    validator: (v) => v != _password.text ? 'Kata sandi tidak sama.' : null,
                  ),
                  if (auth.errorMessage != null) ...[
                    const SizedBox(height: 14),
                    Text(
                      auth.errorMessage!,
                      style: GoogleFonts.poppins(fontSize: 12.5, color: AppColors.dangerText),
                    ),
                  ],
                  const SizedBox(height: 24),
                  FilledButton(
                    onPressed: auth.isLoading ? null : _submit,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.brandBlue,
                      minimumSize: const Size.fromHeight(50),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    child: auth.isLoading
                        ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5))
                        : const Text('Simpan dan lanjutkan'),
                  ),
                  const SizedBox(height: 8),
                  TextButton(onPressed: auth.isLoading ? null : _logout, child: const Text('Keluar')),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
