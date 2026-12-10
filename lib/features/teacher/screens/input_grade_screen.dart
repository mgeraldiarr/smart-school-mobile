import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_colors.dart';
import '../models/student_grade.dart';
import '../providers/grade_provider.dart';

/// Tambah atau ubah satu nilai (jenis, judul, skor, tanggal, catatan).
/// Mengembalikan `true` lewat Navigator.pop bila tersimpan di server.
class InputGradeScreen extends StatefulWidget {
  final StudentGradeSummary student;

  /// Null = nilai baru.
  final GradeEntry? entry;

  const InputGradeScreen({super.key, required this.student, this.entry});

  @override
  State<InputGradeScreen> createState() => _InputGradeScreenState();
}

class _InputGradeScreenState extends State<InputGradeScreen> {
  final _formKey = GlobalKey<FormState>();
  late AssessmentType _type = widget.entry?.type ?? AssessmentType.tugas;
  late final _title = TextEditingController(text: widget.entry?.title ?? '');
  late final _score = TextEditingController(
    text: widget.entry == null ? '' : formatScore(widget.entry!.score).replaceAll(',', '.'),
  );
  late final _notes = TextEditingController(text: widget.entry?.notes ?? '');
  late DateTime _date = widget.entry?.date ?? DateTime.now();

  bool get _editing => widget.entry != null;

  @override
  void dispose() {
    _title.dispose();
    _score.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(DateTime.now().year - 1),
      lastDate: DateTime.now(),
    );
    if (picked != null) setState(() => _date = picked);
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) return;

    final grades = context.read<GradeProvider>();
    final ok = await grades.save(GradeEntry(
      id: widget.entry?.id ?? 0,
      studentId: widget.student.studentId,
      type: _type,
      title: _title.text.trim(),
      score: double.parse(_score.text.replaceAll(',', '.')),
      notes: _notes.text.trim().isEmpty ? null : _notes.text.trim(),
      date: _date,
    ));
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop(true);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(grades.errorMessage ?? 'Gagal menyimpan nilai. Silakan coba lagi.'),
          backgroundColor: AppColors.dangerText,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final grades = context.watch<GradeProvider>();

    return Scaffold(
      backgroundColor: AppColors.pageBackground,
      appBar: AppBar(
        title: Text(_editing ? 'Ubah Nilai' : 'Tambah Nilai', style: const TextStyle(fontWeight: FontWeight.w700)),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text(widget.student.name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            Text(
              'NIS ${widget.student.nis} · ${grades.selected?.label ?? '-'}',
              style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
            ),
            const SizedBox(height: 20),
            const Text('Jenis penilaian', style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            SegmentedButton<AssessmentType>(
              segments: [
                for (final t in AssessmentType.values) ButtonSegment(value: t, label: Text(t.label)),
              ],
              selected: {_type},
              // Server tidak mengizinkan mengubah jenis nilai yang sudah ada.
              onSelectionChanged: _editing ? null : (s) => setState(() => _type = s.first),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _title,
              maxLength: 100,
              decoration: _decoration('Judul', hint: 'Contoh: Tugas 1 Persamaan Linier'),
              validator: (v) => (v == null || v.trim().isEmpty) ? 'Judul wajib diisi' : null,
            ),
            const SizedBox(height: 8),
            TextFormField(
              controller: _score,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
              decoration: _decoration('Nilai (0-100)'),
              validator: (v) {
                final value = double.tryParse((v ?? '').replaceAll(',', '.'));
                return isValidScore(value) ? null : 'Isi angka 0 sampai 100';
              },
            ),
            const SizedBox(height: 16),
            InkWell(
              onTap: _pickDate,
              child: InputDecorator(
                decoration: _decoration('Tanggal penilaian'),
                child: Text(DateFormat('EEEE, d MMMM yyyy', 'id_ID').format(_date)),
              ),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _notes,
              maxLength: 500,
              maxLines: 3,
              decoration: _decoration('Catatan (opsional)'),
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: grades.isSaving ? null : _save,
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
              child: grades.isSaving
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  : Text(_editing ? 'Simpan perubahan' : 'Simpan nilai'),
            ),
          ],
        ),
      ),
    );
  }

  InputDecoration _decoration(String label, {String? hint}) => InputDecoration(
    labelText: label,
    hintText: hint,
    filled: true,
    fillColor: Colors.white,
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
  );
}
