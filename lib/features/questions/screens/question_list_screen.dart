import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_colors.dart';
import '../../auth/providers/auth_provider.dart';
import '../models/question.dart';
import '../providers/question_provider.dart';
import '../widgets/question_status_chip.dart';
import 'ask_teacher_screen.dart';
import 'question_thread_screen.dart';

/// Daftar percakapan Tanya Guru milik guru atau wali yang masuk.
class QuestionListScreen extends StatefulWidget {
  const QuestionListScreen({super.key});

  static Route<void> route() => MaterialPageRoute(builder: (_) => const QuestionListScreen());

  @override
  State<QuestionListScreen> createState() => _QuestionListScreenState();
}

class _QuestionListScreenState extends State<QuestionListScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => context.read<QuestionProvider>().refresh());
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<QuestionProvider>();
    final teacher = context.watch<AuthProvider>().userRole == 'teacher';

    return Scaffold(
      backgroundColor: AppColors.pageBackground,
      appBar: AppBar(
        title: Text(
          teacher ? 'Pertanyaan Wali Murid' : 'Tanya Guru',
          style: GoogleFonts.poppins(fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.textDark),
        ),
      ),
      floatingActionButton: teacher
          ? null
          : FloatingActionButton.extended(
              onPressed: () => Navigator.of(context).push(AskTeacherScreen.route()),
              backgroundColor: AppColors.brandBlue,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.edit_outlined),
              label: const Text('Buat pertanyaan'),
            ),
      body: RefreshIndicator(
        color: AppColors.brandBlue,
        onRefresh: p.refresh,
        child: p.items.isEmpty
            ? _empty(p, teacher)
            : ListView.separated(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 96),
                itemCount: p.items.length,
                separatorBuilder: (_, _) => const SizedBox(height: 12),
                itemBuilder: (_, i) => _QuestionTile(question: p.items[i], teacher: teacher),
              ),
      ),
    );
  }

  Widget _empty(QuestionProvider p, bool teacher) {
    if (p.listError == null && !p.hasLoaded) {
      return const Center(child: CircularProgressIndicator(color: AppColors.brandBlue));
    }
    final text = p.listError ??
        (teacher
            ? 'Belum ada pertanyaan dari wali murid.'
            : 'Belum ada pertanyaan. Anda bisa bertanya ke wali kelas atau guru mapel anak Anda.');
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 80),
      children: [
        Icon(
          p.listError != null ? Icons.cloud_off_rounded : Icons.forum_outlined,
          size: 42,
          color: AppColors.textFaint,
        ),
        const SizedBox(height: 12),
        Text(
          text,
          textAlign: TextAlign.center,
          style: GoogleFonts.poppins(fontSize: 13, color: AppColors.textMuted),
        ),
        if (p.listError != null)
          Center(child: TextButton(onPressed: p.refresh, child: const Text('Coba lagi'))),
      ],
    );
  }
}

class _QuestionTile extends StatelessWidget {
  final Question question;
  final bool teacher;

  const _QuestionTile({required this.question, required this.teacher});

  @override
  Widget build(BuildContext context) {
    final unread = question.unreadCount > 0;

    return Material(
      color: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: unread ? AppColors.brandBorder : AppColors.border),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => Navigator.of(context).push(QuestionThreadScreen.route(question.id)),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      question.otherName(teacher: teacher),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.poppins(fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.textDark),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    questionTimeLabel(question.lastMessageAt, DateTime.now()),
                    style: GoogleFonts.poppins(fontSize: 11, color: AppColors.textFaint),
                  ),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                '${question.topic} • ${question.studentName} (${question.className})',
                style: GoogleFonts.poppins(fontSize: 12, color: AppColors.textMuted),
              ),
              const SizedBox(height: 8),
              Text(
                question.lastMessage,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.poppins(
                  fontSize: 13,
                  color: AppColors.textDark,
                  fontWeight: unread ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  QuestionStatusChip(status: question.status, teacher: teacher),
                  const Spacer(),
                  if (unread) Badge(label: Text('${question.unreadCount}'), backgroundColor: AppColors.dangerRed),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
