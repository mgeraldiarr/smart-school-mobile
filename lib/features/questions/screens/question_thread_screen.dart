import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_colors.dart';
import '../../auth/providers/auth_provider.dart';
import '../models/question.dart';
import '../providers/question_provider.dart';
import '../widgets/question_status_chip.dart';

/// Satu percakapan Tanya Guru: baca, balas, dan tandai selesai.
class QuestionThreadScreen extends StatefulWidget {
  final int questionId;

  const QuestionThreadScreen({super.key, required this.questionId});

  static Route<void> route(int id) => MaterialPageRoute(builder: (_) => QuestionThreadScreen(questionId: id));

  @override
  State<QuestionThreadScreen> createState() => _QuestionThreadScreenState();
}

class _QuestionThreadScreenState extends State<QuestionThreadScreen> {
  final _input = TextEditingController();
  late final QuestionProvider _questions;

  @override
  void initState() {
    super.initState();
    _questions = context.read<QuestionProvider>();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _questions.openThread(widget.questionId, owner: this);
    });
  }

  @override
  void dispose() {
    _questions.leaveThread(this);
    _input.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_input.text.trim().isEmpty) return;
    // Tulisan baru dihapus setelah terkirim, supaya tidak hilang saat gagal.
    final sent = await _questions.reply(widget.questionId, _input.text);
    if (!mounted) return;
    sent ? _input.clear() : _showError();
  }

  Future<void> _close() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Tandai selesai?'),
        content: const Text('Percakapan ini tidak bisa dibalas lagi, tetapi tetap bisa dibaca.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Batal')),
          TextButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Tandai selesai')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final closed = await _questions.close(widget.questionId);
    if (mounted && !closed) _showError();
  }

  void _showError() {
    final message = _questions.actionError;
    if (message == null) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<QuestionProvider>();
    final teacher = context.watch<AuthProvider>().userRole == 'teacher';
    final current = p.thread;
    final question = current?.id == widget.questionId ? current : null;

    return Scaffold(
      backgroundColor: AppColors.pageBackground,
      appBar: AppBar(
        titleSpacing: 0,
        title: question == null
            ? null
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    question.otherName(teacher: teacher),
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.poppins(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.textDark),
                  ),
                  Text(
                    '${question.topic} • ${question.studentName} (${question.className})',
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.poppins(fontSize: 11.5, color: AppColors.textMuted),
                  ),
                ],
              ),
        actions: [
          if (question != null && !question.isClosed)
            IconButton(
              tooltip: 'Tandai selesai',
              onPressed: p.isSending ? null : _close,
              icon: const Icon(Icons.check_circle_outline_rounded),
            ),
        ],
      ),
      body: question == null
          ? _placeholder(p)
          : Column(
              children: [
                Expanded(
                  // Dibalik agar pesan terbaru selalu terlihat, juga saat keyboard muncul.
                  child: ListView.builder(
                    reverse: true,
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
                    itemCount: question.messages.length + 1,
                    itemBuilder: (_, i) {
                      if (i == question.messages.length) {
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Center(child: QuestionStatusChip(status: question.status, teacher: teacher)),
                        );
                      }
                      final message = question.messages[question.messages.length - 1 - i];
                      return _Bubble(message: message, mine: message.fromTeacher == teacher);
                    },
                  ),
                ),
                question.isClosed ? _closedNote(teacher) : _composer(p),
              ],
            ),
    );
  }

  Widget _placeholder(QuestionProvider p) {
    if (p.threadError == null) {
      return const Center(child: CircularProgressIndicator(color: AppColors.brandBlue));
    }
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              p.threadError!,
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(fontSize: 13, color: AppColors.textMuted),
            ),
            TextButton(
              onPressed: () => p.openThread(widget.questionId, owner: this),
              child: const Text('Coba lagi'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _closedNote(bool teacher) => SafeArea(
    top: false,
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Text(
        teacher
            ? 'Percakapan ini sudah ditutup.'
            : 'Percakapan ini sudah ditutup. Buat pertanyaan baru bila masih ada yang ingin dibahas.',
        textAlign: TextAlign.center,
        style: GoogleFonts.poppins(fontSize: 12, color: AppColors.textMuted),
      ),
    ),
  );

  Widget _composer(QuestionProvider p) => Container(
    decoration: const BoxDecoration(
      color: AppColors.surface,
      border: Border(top: BorderSide(color: AppColors.border)),
    ),
    child: SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: TextField(
                controller: _input,
                minLines: 1,
                maxLines: 5,
                maxLength: 1000,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  hintText: 'Tulis balasan',
                  border: InputBorder.none,
                  counterText: '',
                ),
              ),
            ),
            IconButton(
              tooltip: 'Kirim',
              onPressed: p.isSending ? null : _send,
              color: AppColors.brandBlue,
              icon: p.isSending
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.send_rounded),
            ),
          ],
        ),
      ),
    ),
  );
}

class _Bubble extends StatelessWidget {
  final QuestionMessage message;
  final bool mine;

  const _Bubble({required this.message, required this.mine});

  @override
  Widget build(BuildContext context) => Align(
    alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
    child: Container(
      constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.78),
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
      decoration: BoxDecoration(
        color: mine ? AppColors.brandBlue : AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: mine ? null : Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            message.body,
            style: GoogleFonts.poppins(fontSize: 13.5, height: 1.45, color: mine ? Colors.white : AppColors.textDark),
          ),
          const SizedBox(height: 4),
          Text(
            questionTimeLabel(message.createdAt, DateTime.now()),
            style: GoogleFonts.poppins(
              fontSize: 10.5,
              color: mine ? Colors.white.withValues(alpha: 0.8) : AppColors.textMuted,
            ),
          ),
        ],
      ),
    ),
  );
}
