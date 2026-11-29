import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../constants/api_constants.dart';
import '../constants/app_colors.dart';
import '../network/api_service.dart';
import 'app_dialog.dart';

/// Dialog ubah kata sandi untuk guru dan wali murid.
/// Mengembalikan true bila kata sandi berhasil diubah.
Future<bool> showChangePasswordDialog(BuildContext context) async {
  final changed = await showDialog<bool>(
    context: context,
    builder: (_) => const _ChangePasswordDialog(),
  );
  return changed ?? false;
}

class _ChangePasswordDialog extends StatefulWidget {
  const _ChangePasswordDialog();

  @override
  State<_ChangePasswordDialog> createState() => _ChangePasswordDialogState();
}

class _ChangePasswordDialogState extends State<_ChangePasswordDialog> {
  static const int _minLength = 8;

  final _formKey = GlobalKey<FormState>();
  final _oldController = TextEditingController();
  final _newController = TextEditingController();
  final _confirmController = TextEditingController();

  @override
  void dispose() {
    _oldController.dispose();
    _newController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  bool _saving = false;
  String? _serverError;

  /// POST /auth/change-password. Sesi di perangkat lain diakhiri oleh server.
  Future<void> _save() async {
    if (_saving || !_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _serverError = null;
    });
    try {
      await ApiService().post(ApiConstants.changePassword, data: {
        'current_password': _oldController.text,
        'password': _newController.text,
        'password_confirmation': _confirmController.text,
      });
      if (mounted) Navigator.of(context).pop(true);
    } on DioException catch (e) {
      final body = e.response?.data;
      final errors = body is Map ? body['errors'] : null;
      setState(() {
        _saving = false;
        _serverError = errors is Map && errors.isNotEmpty
            ? (errors.values.first as List).first.toString()
            : body is Map && body['message'] is String
                ? body['message'] as String
                : 'Gagal mengubah kata sandi. Periksa koneksi ke server.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppColors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: dialogTitle('Ubah Kata Sandi'),
      content: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _oldController,
                obscureText: true,
                style: GoogleFonts.poppins(fontSize: 13.5),
                decoration: dialogFieldDecoration(
                  'Kata Sandi Lama',
                  Icons.lock_outline_rounded,
                ),
                validator: (v) => (v == null || v.isEmpty)
                    ? 'Kata sandi lama wajib diisi.'
                    : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _newController,
                obscureText: true,
                style: GoogleFonts.poppins(fontSize: 13.5),
                decoration: dialogFieldDecoration(
                  'Kata Sandi Baru (Min. $_minLength Karakter)',
                  Icons.lock_outline_rounded,
                ),
                validator: (v) => (v == null || v.length < _minLength)
                    ? 'Minimal $_minLength karakter.'
                    : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _confirmController,
                obscureText: true,
                style: GoogleFonts.poppins(fontSize: 13.5),
                decoration: dialogFieldDecoration(
                  'Konfirmasi Kata Sandi Baru',
                  Icons.lock_outline_rounded,
                ),
                validator: (v) => v != _newController.text
                    ? 'Konfirmasi kata sandi tidak cocok.'
                    : null,
              ),
              if (_serverError != null) ...[
                const SizedBox(height: 12),
                Text(
                  _serverError!,
                  style: GoogleFonts.poppins(fontSize: 12, color: AppColors.dangerRed),
                ),
              ],
              if (_saving) ...[
                const SizedBox(height: 12),
                const LinearProgressIndicator(),
              ],
            ],
          ),
        ),
      ),
      actions: dialogActions(context, () => _save()),
    );
  }
}
