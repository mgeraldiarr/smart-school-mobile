import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../core/constants/app_colors.dart';

/// Menampilkan loading, error (dengan Coba lagi), kosong, atau isi.
/// Tetap bisa digulir supaya tarik-untuk-refresh berfungsi di semua state.
class AdminStateView extends StatelessWidget {
  final bool isLoading;
  final String? errorMessage;
  final bool isEmpty;
  final String emptyMessage;
  final VoidCallback onRetry;
  final Widget child;

  const AdminStateView({
    super.key,
    required this.isLoading,
    required this.errorMessage,
    required this.isEmpty,
    required this.emptyMessage,
    required this.onRetry,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    if (isLoading) return const Center(child: CircularProgressIndicator());
    if (errorMessage != null) {
      return _scrollable(
        icon: Icons.cloud_off_outlined,
        message: errorMessage!,
        action: FilledButton(onPressed: onRetry, child: const Text('Coba lagi')),
      );
    }
    if (isEmpty) {
      return _scrollable(icon: Icons.inbox_outlined, message: emptyMessage);
    }
    return child;
  }

  Widget _scrollable({required IconData icon, required String message, Widget? action}) {
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: constraints.maxHeight),
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 48, color: AppColors.textMuted),
                  const SizedBox(height: 12),
                  Text(
                    message,
                    textAlign: TextAlign.center,
                    style: GoogleFonts.poppins(fontSize: 13, color: AppColors.textMuted),
                  ),
                  if (action != null) ...[const SizedBox(height: 16), action],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
