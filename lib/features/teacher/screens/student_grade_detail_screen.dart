import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_colors.dart';
import '../models/student_grade.dart';
import '../providers/grade_provider.dart';
import 'input_grade_screen.dart';

/// Semua nilai satu siswa untuk kelas+mapel terpilih: tambah, ubah, hapus.
class StudentGradeDetailScreen extends StatelessWidget {
  final int studentId;

  const StudentGradeDetailScreen({super.key, required this.studentId});

  Future<void> _openForm(BuildContext context, StudentGradeSummary row, {GradeEntry? entry}) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => InputGradeScreen(student: row, entry: entry)),
    );
    if (saved == true && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Nilai ${row.name} tersimpan.')),
      );
    }
  }

  Future<void> _delete(BuildContext context, GradeEntry entry) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus nilai?'),
        content: Text('${entry.type.label} "${entry.title}" (${formatScore(entry.score)}) akan dihapus.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Hapus', style: TextStyle(color: AppColors.dangerText)),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;

    final grades = context.read<GradeProvider>();
    final ok = await grades.delete(entry);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(ok ? 'Nilai dihapus.' : grades.errorMessage ?? 'Gagal menghapus nilai.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final grades = context.watch<GradeProvider>();
    final row = grades.rowOf(studentId);
    final assignment = grades.selected;

    if (row == null || assignment == null) {
      return const Scaffold(body: Center(child: Text('Data siswa tidak ditemukan.')));
    }

    final finalAverage = row.finalAverage;

    return Scaffold(
      backgroundColor: AppColors.pageBackground,
      appBar: AppBar(
        title: Text(row.name, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: grades.isSaving ? null : () => _openForm(context, row),
        icon: const Icon(Icons.add),
        label: const Text('Tambah nilai'),
      ),
      body: RefreshIndicator(
        onRefresh: grades.refreshRows,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 96),
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('NIS ${row.nis} · ${assignment.label}', style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      for (final t in AssessmentType.values)
                        Expanded(child: _Stat(label: t.label, value: row.averageOf(t))),
                      Expanded(child: _Stat(label: 'Akhir', value: finalAverage, bold: true)),
                    ],
                  ),
                  if (finalAverage != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      'Predikat ${GradePredicate.fromAverage(finalAverage).letter} · '
                      '${GradePredicate.fromAverage(finalAverage).description}',
                      style: const TextStyle(fontSize: 12, color: AppColors.brandBlue, fontWeight: FontWeight.w600),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 16),
            if (row.entries.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 40),
                child: Text(
                  'Belum ada nilai. Tekan "Tambah nilai" untuk mengisi.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.textMuted, fontSize: 13),
                ),
              )
            else
              for (final entry in row.entries)
                Card(
                  elevation: 0,
                  margin: const EdgeInsets.only(bottom: 10),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                    side: BorderSide(color: AppColors.border),
                  ),
                  child: ListTile(
                    onTap: () => _openForm(context, row, entry: entry),
                    leading: CircleAvatar(
                      backgroundColor: AppColors.brandTint,
                      child: Text(
                        entry.type.label,
                        style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: AppColors.brandBlue),
                      ),
                    ),
                    title: Text(entry.title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                    subtitle: Text(
                      DateFormat('d MMM yyyy', 'id_ID').format(entry.date) +
                          (entry.notes?.isNotEmpty == true ? ' · ${entry.notes}' : ''),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          formatScore(entry.score),
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: AppColors.brandBlue),
                        ),
                        IconButton(
                          tooltip: 'Hapus',
                          icon: const Icon(Icons.delete_outline, color: AppColors.dangerText),
                          onPressed: grades.isSaving ? null : () => _delete(context, entry),
                        ),
                      ],
                    ),
                  ),
                ),
          ],
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  final String label;
  final double? value;
  final bool bold;

  const _Stat({required this.label, required this.value, this.bold = false});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(label, style: const TextStyle(fontSize: 11, color: AppColors.textMuted)),
        const SizedBox(height: 2),
        Text(
          value == null ? '-' : formatScore(value!),
          style: TextStyle(
            fontSize: bold ? 18 : 16,
            fontWeight: FontWeight.bold,
            color: bold ? AppColors.successText : AppColors.textDark,
          ),
        ),
      ],
    );
  }
}
