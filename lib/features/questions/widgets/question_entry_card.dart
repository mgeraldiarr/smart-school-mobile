import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_colors.dart';
import '../providers/question_provider.dart';
import '../screens/question_list_screen.dart';

/// Pintu masuk Tanya Guru di beranda guru dan wali.
class QuestionEntryCard extends StatelessWidget {
  final bool teacher;

  const QuestionEntryCard({super.key, required this.teacher});

  @override
  Widget build(BuildContext context) {
    final p = context.watch<QuestionProvider>();
    final unread = p.unreadCount;
    final waiting = p.waitingCount;
    final subtitle = teacher
        ? (waiting > 0 ? '$waiting pertanyaan perlu dibalas' : 'Tidak ada yang perlu dibalas')
        : (unread > 0 ? '$unread balasan baru' : 'Bertanya ke wali kelas atau guru mapel');

    return Material(
      color: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: unread > 0 ? AppColors.brandBorder : AppColors.border),
      ),
      child: InkWell(
        onTap: () => Navigator.of(context).push(QuestionListScreen.route()),
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(color: AppColors.brandTint, borderRadius: BorderRadius.circular(14)),
                child: const Icon(Icons.forum_outlined, color: AppColors.brandBlue, size: 24),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      teacher ? 'Pertanyaan Wali Murid' : 'Tanya Guru',
                      style: GoogleFonts.poppins(fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.textDark),
                    ),
                    const SizedBox(height: 2),
                    Text(subtitle, style: GoogleFonts.poppins(fontSize: 12, color: AppColors.textMuted)),
                  ],
                ),
              ),
              if (unread > 0)
                Badge(label: Text('$unread'), backgroundColor: AppColors.dangerRed)
              else
                const Icon(Icons.chevron_right_rounded, color: AppColors.textFaint),
            ],
          ),
        ),
      ),
    );
  }
}
