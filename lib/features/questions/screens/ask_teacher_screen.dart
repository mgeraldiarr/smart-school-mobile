import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_colors.dart';
import '../../auth/providers/auth_provider.dart';
import '../../parent/models/parent_profile.dart';
import '../../parent/providers/parent_provider.dart';
import '../models/question.dart';
import '../providers/question_provider.dart';
import 'question_thread_screen.dart';

/// Formulir pertanyaan baru: anak, guru, topik, lalu isi pertanyaan.
class AskTeacherScreen extends StatefulWidget {
  const AskTeacherScreen({super.key});

  static Route<void> route() => MaterialPageRoute(builder: (_) => const AskTeacherScreen());

  @override
  State<AskTeacherScreen> createState() => _AskTeacherScreenState();
}

class _AskTeacherScreenState extends State<AskTeacherScreen> {
  final _message = TextEditingController();

  late final List<LinkedStudent> _children;
  LinkedStudent? _child;
  AskOptions? _options;
  String? _loadError;
  int? _teacherId;
  String? _topic;

  @override
  void initState() {
    super.initState();
    final profile = ParentProfile.fromUserData(context.read<AuthProvider>().userData);
    _children = profile.children.where((c) => c.id != null).toList();
    // Anak yang sedang ditampilkan di beranda dipilih lebih dulu.
    final shownId = context.read<ParentProvider>().studentId;
    _child = _children.where((c) => c.id == shownId).firstOrNull ?? _children.firstOrNull;
    _message.addListener(() => setState(() {}));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _loadOptions();
    });
  }

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  Future<void> _loadOptions() async {
    final child = _child;
    setState(() {
      _options = null;
      _teacherId = null;
      _loadError = child == null ? 'Akun Anda belum tertaut ke data anak. Hubungi admin sekolah.' : null;
    });
    if (child == null) return;

    final questions = context.read<QuestionProvider>();
    final options = await questions.loadAskOptions(child.id!);
    if (!mounted || _child != child) return; // Anak sudah diganti saat menunggu.
    setState(() {
      _options = options;
      _loadError = options == null ? questions.actionError ?? 'Daftar guru gagal dimuat.' : null;
    });
  }

  bool get _complete => _teacherId != null && _topic != null && _message.text.trim().isNotEmpty;

  Future<void> _submit() async {
    final questions = context.read<QuestionProvider>();
    final question = await questions.ask(
      studentId: _child!.id!,
      teacherId: _teacherId!,
      topic: _topic!,
      message: _message.text,
    );
    if (!mounted) return;
    if (question != null) {
      Navigator.of(context).pushReplacement(QuestionThreadScreen.route(question.id));
      return;
    }
    final error = questions.actionError;
    if (error == null) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(error), behavior: SnackBarBehavior.floating),
    );
  }

  @override
  Widget build(BuildContext context) {
    final sending = context.watch<QuestionProvider>().isSending;

    return Scaffold(
      backgroundColor: AppColors.pageBackground,
      appBar: AppBar(
        title: Text(
          'Buat pertanyaan',
          style: GoogleFonts.poppins(fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.textDark),
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_children.length > 1) ...[
                    _label('Tentang anak'),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final c in _children)
                          ChoiceChip(
                            label: Text('${c.fullName} (${c.className})'),
                            selected: c.id == _child?.id,
                            onSelected: (_) {
                              if (c.id == _child?.id) return;
                              _child = c;
                              _loadOptions();
                            },
                          ),
                      ],
                    ),
                    const SizedBox(height: 20),
                  ],
                  ..._form(),
                ],
              ),
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
              child: SizedBox(
                width: double.infinity,
                height: 48,
                child: FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: AppColors.brandBlue),
                  onPressed: _complete && !sending ? _submit : null,
                  child: sending
                      ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Text('Kirim ke guru'),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _form() {
    final options = _options;
    if (_loadError != null) {
      return [
        _note(_loadError!),
        if (_child != null)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(onPressed: _loadOptions, child: const Text('Coba lagi')),
          ),
      ];
    }
    if (options == null) {
      return const [
        Padding(
          padding: EdgeInsets.symmetric(vertical: 48),
          child: Center(child: CircularProgressIndicator(color: AppColors.brandBlue)),
        ),
      ];
    }
    if (options.teachers.isEmpty) {
      return [_note('Kelas ini belum punya jadwal atau wali kelas, jadi belum ada guru yang bisa ditanya.')];
    }
    return [
      _label('Pilih guru'),
      for (final t in options.teachers)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: _TeacherOption(
            teacher: t,
            selected: t.id == _teacherId,
            onTap: () => setState(() => _teacherId = t.id),
          ),
        ),
      const SizedBox(height: 12),
      _label('Topik'),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final topic in options.topics)
            ChoiceChip(
              label: Text(topic),
              selected: topic == _topic,
              onSelected: (_) => setState(() => _topic = topic),
            ),
        ],
      ),
      const SizedBox(height: 20),
      _label('Pertanyaan Anda'),
      TextField(
        controller: _message,
        minLines: 4,
        maxLines: 8,
        maxLength: 1000,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(
          hintText: 'Tulis pertanyaan Anda',
          filled: true,
          fillColor: AppColors.surface,
          border: _border,
          enabledBorder: _border,
        ),
      ),
    ];
  }

  static final _border = OutlineInputBorder(
    borderRadius: BorderRadius.circular(14),
    borderSide: const BorderSide(color: AppColors.border),
  );

  Widget _note(String text) => Text(text, style: GoogleFonts.poppins(fontSize: 13, color: AppColors.textMuted));

  Widget _label(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Text(
      text,
      style: GoogleFonts.poppins(fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.textDark),
    ),
  );
}

class _TeacherOption extends StatelessWidget {
  final AskableTeacher teacher;
  final bool selected;
  final VoidCallback onTap;

  const _TeacherOption({required this.teacher, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) => Semantics(
    selected: selected,
    button: true,
    child: Material(
      color: selected ? AppColors.brandTint : AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: selected ? AppColors.brandBlue : AppColors.border),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      teacher.name,
                      style: GoogleFonts.poppins(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textDark,
                      ),
                    ),
                    Text(teacher.role, style: GoogleFonts.poppins(fontSize: 12, color: AppColors.textMuted)),
                  ],
                ),
              ),
              Icon(
                selected ? Icons.check_circle_rounded : Icons.circle_outlined,
                color: selected ? AppColors.brandBlue : AppColors.textMuted,
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
