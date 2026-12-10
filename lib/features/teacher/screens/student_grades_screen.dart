import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_colors.dart';
import '../models/student_grade.dart';
import '../providers/grade_provider.dart';
import 'student_grade_detail_screen.dart';

/// Rekap nilai siswa per kelas+mapel yang diajar guru (data dari server).
class StudentGradesScreen extends StatefulWidget {
  const StudentGradesScreen({super.key});

  @override
  State<StudentGradesScreen> createState() => _StudentGradesScreenState();
}

class _StudentGradesScreenState extends State<StudentGradesScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => context.read<GradeProvider>().load());
  }

  Future<void> _openStudent(StudentGradeSummary row) async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => StudentGradeDetailScreen(studentId: row.studentId)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final grades = context.watch<GradeProvider>();

    return Scaffold(
      backgroundColor: AppColors.pageBackground,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(bottom: BorderSide(color: AppColors.border)),
            ),
            child: const SafeArea(
              bottom: false,
              child: Padding(
                padding: EdgeInsets.fromLTRB(20, 14, 20, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Nilai Siswa',
                      style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: AppColors.textDark),
                    ),
                    SizedBox(height: 4),
                    Text(
                      'Nilai Tugas, UTS, dan UAS per kelas yang Anda ajar',
                      style: TextStyle(fontSize: 12.5, color: AppColors.textMuted),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: grades.load,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
                children: _buildBody(grades),
              ),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _buildBody(GradeProvider grades) {
    if (grades.isLoading && grades.assignments.isEmpty) {
      return const [SizedBox(height: 120), Center(child: CircularProgressIndicator())];
    }
    if (grades.errorMessage != null && grades.rows.isEmpty) {
      return [_message(Icons.cloud_off_outlined, grades.errorMessage!, onRetry: grades.load)];
    }
    if (grades.assignments.isEmpty) {
      return [
        _message(
          Icons.event_busy_outlined,
          'Anda belum punya jadwal mengajar. Jadwal diatur admin sekolah di web.',
        ),
      ];
    }

    return [
      DropdownButtonFormField<TeachingAssignment>(
        initialValue: grades.selected,
        isExpanded: true,
        decoration: InputDecoration(
          labelText: 'Kelas · Mata pelajaran',
          filled: true,
          fillColor: Colors.white,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
        ),
        items: [
          for (final a in grades.assignments) DropdownMenuItem(value: a, child: Text(a.label)),
        ],
        onChanged: (a) {
          if (a != null) grades.select(a);
        },
      ),
      const SizedBox(height: 18),
      Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          const Text(
            'Daftar Nilai',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: AppColors.textDark),
          ),
          Text(
            '${grades.rows.length} siswa',
            style: const TextStyle(fontSize: 12, color: AppColors.brandBlue, fontWeight: FontWeight.w600),
          ),
        ],
      ),
      const SizedBox(height: 10),
      if (grades.isLoading)
        const Padding(
          padding: EdgeInsets.all(24),
          child: Center(child: CircularProgressIndicator()),
        )
      else if (grades.rows.isEmpty)
        _message(Icons.groups_outlined, 'Belum ada siswa aktif di kelas ini.')
      else
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            children: [
              const _HeaderRow(),
              Divider(height: 1, color: AppColors.border),
              for (final (i, row) in grades.rows.indexed) ...[
                if (i > 0) Divider(height: 1, color: AppColors.border),
                _StudentRow(number: i + 1, row: row, onTap: () => _openStudent(row)),
              ],
            ],
          ),
        ),
    ];
  }

  Widget _message(IconData icon, String text, {VoidCallback? onRetry}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 12),
      child: Column(
        children: [
          Icon(icon, size: 48, color: AppColors.textFaint),
          const SizedBox(height: 12),
          Text(text, textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: AppColors.textMuted)),
          if (onRetry != null) ...[
            const SizedBox(height: 16),
            FilledButton(onPressed: onRetry, child: const Text('Coba lagi')),
          ],
        ],
      ),
    );
  }
}

const _headerStyle = TextStyle(fontSize: 11, color: AppColors.textMuted, fontWeight: FontWeight.w600);

class _HeaderRow extends StatelessWidget {
  const _HeaderRow();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          Expanded(child: Text('Siswa', style: _headerStyle)),
          SizedBox(width: 44, child: Text('Tugas', textAlign: TextAlign.center, style: _headerStyle)),
          SizedBox(width: 40, child: Text('UTS', textAlign: TextAlign.center, style: _headerStyle)),
          SizedBox(width: 40, child: Text('UAS', textAlign: TextAlign.center, style: _headerStyle)),
          SizedBox(width: 44, child: Text('Akhir', textAlign: TextAlign.center, style: _headerStyle)),
        ],
      ),
    );
  }
}

class _StudentRow extends StatelessWidget {
  final int number;
  final StudentGradeSummary row;
  final VoidCallback onTap;

  const _StudentRow({required this.number, required this.row, required this.onTap});

  String _score(double? value) => value == null ? '-' : formatScore(value);

  @override
  Widget build(BuildContext context) {
    const scoreStyle = TextStyle(fontWeight: FontWeight.bold, color: AppColors.brandBlue, fontSize: 13);
    final finalAverage = row.finalAverage;

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Expanded(
              child: Row(
                children: [
                  Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: AppColors.brandTint,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      '$number',
                      style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.brandBlue, fontSize: 12),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      row.name,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: AppColors.textDark),
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(width: 44, child: Text(_score(row.averageOf(AssessmentType.tugas)), textAlign: TextAlign.center, style: scoreStyle)),
            SizedBox(width: 40, child: Text(_score(row.averageOf(AssessmentType.uts)), textAlign: TextAlign.center, style: scoreStyle)),
            SizedBox(width: 40, child: Text(_score(row.averageOf(AssessmentType.uas)), textAlign: TextAlign.center, style: scoreStyle)),
            SizedBox(
              width: 44,
              child: Text(
                _score(finalAverage),
                textAlign: TextAlign.center,
                style: scoreStyle.copyWith(
                  color: finalAverage == null
                      ? AppColors.textMuted
                      : finalAverage < GradePredicate.b.minAverage
                          ? AppColors.dangerText
                          : AppColors.successText,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
