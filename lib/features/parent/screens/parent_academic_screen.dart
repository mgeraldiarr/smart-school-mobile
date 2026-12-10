import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_colors.dart';
import '../../teacher/models/student_grade.dart' show GradePredicate, formatScore;
import '../models/child_data.dart';
import '../providers/parent_provider.dart';

/// Nilai akademik anak per mata pelajaran (Tugas, UTS, UAS) dari server.
class ParentAcademicScreen extends StatefulWidget {
  const ParentAcademicScreen({super.key});

  @override
  State<ParentAcademicScreen> createState() => _ParentAcademicScreenState();
}

class _ParentAcademicScreenState extends State<ParentAcademicScreen> {
  static const _colors = [
    AppColors.brandBlue,
    AppColors.successGreen,
    AppColors.warningOrange,
    AppColors.violet,
    AppColors.infoBlue,
    AppColors.successText,
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => context.read<ParentProvider>().loadGrades());
  }

  @override
  Widget build(BuildContext context) {
    final parent = context.watch<ParentProvider>();
    final grades = parent.grades;
    final today = parent.today;

    return Scaffold(
      backgroundColor: AppColors.pageBackground,
      body: Column(
        children: [
          Container(
            width: double.infinity,
            decoration: const BoxDecoration(
              color: AppColors.surface,
              border: Border(bottom: BorderSide(color: AppColors.border)),
            ),
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Nilai Akademik',
                        style: GoogleFonts.poppins(fontSize: 20, fontWeight: FontWeight.w700, color: AppColors.textDark)),
                    const SizedBox(height: 4),
                    Text(
                      today == null ? 'Tugas, UTS, dan UAS' : '${today.name} • Kelas ${today.className}',
                      style: GoogleFonts.poppins(color: AppColors.textMuted, fontSize: 12.5),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: parent.loadGrades,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(20),
                children: [
                  if (parent.isLoading('grades') && grades == null)
                    const Padding(padding: EdgeInsets.all(48), child: Center(child: CircularProgressIndicator()))
                  else if (grades == null)
                    _empty(Icons.cloud_off_outlined, parent.errorOf('grades') ?? 'Gagal memuat nilai.', onRetry: parent.loadGrades)
                  else if (grades.subjects.isEmpty)
                    _empty(Icons.menu_book_outlined, 'Belum ada nilai. Nilai muncul setelah guru menginputnya.')
                  else ...[
                    _summary(grades),
                    const SizedBox(height: 24),
                    Row(
                      children: [
                        Expanded(
                          child: Text('Nilai per Mata Pelajaran',
                              style: GoogleFonts.poppins(fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.textDark)),
                        ),
                        Text('${grades.subjects.length} mapel',
                            style: GoogleFonts.poppins(color: AppColors.brandBlue, fontSize: 12)),
                      ],
                    ),
                    const SizedBox(height: 14),
                    for (final (i, subject) in grades.subjects.indexed)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: _subjectCard(subject, _colors[i % _colors.length]),
                      ),
                    Text(
                      'Nilai mapel = rata-rata semua penilaian. Ketuk mapel untuk melihat rinciannya.',
                      style: GoogleFonts.poppins(color: AppColors.textMuted, fontSize: 11, height: 1.6),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _summary(ChildGrades grades) {
    final average = grades.overallAverage ?? 0;
    final predicate = GradePredicate.fromAverage(average);
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: const LinearGradient(colors: [AppColors.brandBlueDeep, AppColors.brandBlueBright]),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Rata-rata nilai', style: GoogleFonts.poppins(color: Colors.white70, fontSize: 13)),
                const SizedBox(height: 6),
                Text(formatScore(average),
                    style: GoogleFonts.poppins(color: Colors.white, fontSize: 38, fontWeight: FontWeight.w800)),
                Text('${grades.totalAssessments} penilaian',
                    style: GoogleFonts.poppins(color: Colors.white70, fontSize: 11)),
              ],
            ),
          ),
          Column(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(18)),
                child: Text(predicate.letter,
                    style: GoogleFonts.poppins(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w800)),
              ),
              const SizedBox(height: 6),
              Text(predicate.description, style: GoogleFonts.poppins(color: Colors.white70, fontSize: 10)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _subjectCard(ChildSubjectGrades subject, Color color) {
    String score(String type) {
      final v = subject.averageOf(type);
      return v == null ? '-' : formatScore(v);
    }

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border, width: 1.2),
      ),
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          leading: Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(14)),
            child: const Icon(Icons.menu_book_outlined, color: Colors.white, size: 24),
          ),
          title: Text(subject.subject,
              style: GoogleFonts.poppins(fontWeight: FontWeight.w700, fontSize: 13.5, color: AppColors.textDark)),
          subtitle: Text(
            'Nilai ${formatScore(subject.average)} • Tugas ${score('Tugas')} • UTS ${score('UTS')} • UAS ${score('UAS')}',
            style: GoogleFonts.poppins(fontSize: 11, color: AppColors.textMuted),
          ),
          children: [
            for (final a in subject.assessments)
              ListTile(
                dense: true,
                title: Text('${a.type} • ${a.title}', style: GoogleFonts.poppins(fontSize: 12.5, fontWeight: FontWeight.w600)),
                subtitle: Text(
                  [
                    if (a.date != null) DateFormat('d MMM yyyy', 'id_ID').format(a.date!),
                    a.teacher,
                    if (a.notes?.isNotEmpty == true) a.notes!,
                  ].join(' • '),
                  style: GoogleFonts.poppins(fontSize: 11),
                ),
                trailing: Text(formatScore(a.score),
                    style: GoogleFonts.poppins(fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.brandBlue)),
              ),
          ],
        ),
      ),
    );
  }

  Widget _empty(IconData icon, String text, {VoidCallback? onRetry}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 48),
    child: Column(
      children: [
        Icon(icon, size: 42, color: AppColors.textMuted),
        const SizedBox(height: 12),
        Text(text, textAlign: TextAlign.center, style: GoogleFonts.poppins(color: AppColors.textMuted, fontSize: 12.5)),
        if (onRetry != null) ...[
          const SizedBox(height: 16),
          FilledButton(onPressed: onRetry, child: const Text('Coba lagi')),
        ],
      ],
    ),
  );
}
