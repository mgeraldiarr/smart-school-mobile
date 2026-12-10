import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../core/constants/app_colors.dart';
import '../models/question.dart';

class QuestionStatusChip extends StatelessWidget {
  final QuestionStatus status;
  final bool teacher;

  const QuestionStatusChip({super.key, required this.status, required this.teacher});

  @override
  Widget build(BuildContext context) {
    final (color, background) = switch (status) {
      QuestionStatus.waiting => (AppColors.warningText, AppColors.warningTint),
      QuestionStatus.answered => (AppColors.successText, AppColors.successTint),
      QuestionStatus.closed => (AppColors.textMuted, AppColors.border),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(20)),
      child: Text(
        status.labelFor(teacher: teacher),
        style: GoogleFonts.poppins(fontSize: 11, fontWeight: FontWeight.w600, color: color),
      ),
    );
  }
}
