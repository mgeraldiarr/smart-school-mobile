/// Ringkasan profil guru dari GET /teacher/profile: wali kelas, kelas dan
/// mapel yang diampu, serta beban mengajar per minggu (diatur admin di web).
class TeacherProfileSummary {
  final String? homeroomClass;
  final List<String> classes;
  final List<String> subjects;
  final int lessonsPerWeek;
  final int minutesPerWeek;

  const TeacherProfileSummary({
    this.homeroomClass,
    this.classes = const [],
    this.subjects = const [],
    this.lessonsPerWeek = 0,
    this.minutesPerWeek = 0,
  });

  static const empty = TeacherProfileSummary();

  /// "Matematika" atau "IPA, Matematika"; "-" bila belum punya jadwal.
  String get subjectLabel => subjects.isEmpty ? '-' : subjects.join(', ');

  factory TeacherProfileSummary.fromJson(Map<String, dynamic> json) {
    final homeroom = json['homeroom_class'];
    return TeacherProfileSummary(
      homeroomClass: homeroom is Map ? homeroom['name']?.toString() : null,
      classes: _strings(json['classes']),
      subjects: _strings(json['subjects']),
      lessonsPerWeek: _int(json['lessons_per_week']),
      minutesPerWeek: _int(json['minutes_per_week']),
    );
  }

  static List<String> _strings(dynamic value) =>
      value is List ? [for (final v in value) v.toString()] : const [];

  static int _int(dynamic value) =>
      value is num ? value.toInt() : int.tryParse('${value ?? ''}') ?? 0;
}
