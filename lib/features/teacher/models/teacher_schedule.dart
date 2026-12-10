enum ScheduleStatus { upcoming, ongoing, finished }

/// Status kehadiran guru untuk satu jadwal pada satu tanggal (kontrak API §1).
enum TeacherPresence {
  notConfirmed('Belum_Konfirmasi', 'Belum Konfirmasi'),
  present('Hadir', 'Guru Hadir'),
  unavailable('Berhalangan', 'Berhalangan'),
  substituted('Digantikan', 'Digantikan');

  final String apiValue;
  final String label;

  const TeacherPresence(this.apiValue, this.label);

  static TeacherPresence fromApi(String? value) =>
      values.firstWhere((p) => p.apiValue == value, orElse: () => notConfirmed);
}

/// Pelajaran ditiadakan pada tanggal itu (kontrak API §1: `libur`, `jam_kosong`).
/// Diatur admin di web; pelajarannya tidak bisa dimulai atau diabsen.
class LessonCancellation {
  final String type;
  final String note;

  const LessonCancellation({required this.type, required this.note});

  bool get isHoliday => type == 'libur';

  /// "Libur" / "Jam kosong".
  String get typeLabel => isHoliday ? 'Libur' : 'Jam kosong';

  /// "Libur: Libur semester" / "Jam kosong: Rapat guru".
  String get label => '$typeLabel: $note';

  /// Field `exception` dari server; null bila pelajaran tetap berjalan.
  static LessonCancellation? fromJson(dynamic json) => json is Map
      ? LessonCancellation(type: json['type']?.toString() ?? 'jam_kosong', note: json['note']?.toString() ?? '-')
      : null;
}

/// Ringkasan presensi siswa satu jadwal hari ini (kartu dashboard).
class AttendanceSummary {
  final int total;
  final int hadir;
  final int sakit;
  final int izin;
  final int alpa;
  final int belumAbsen;

  const AttendanceSummary({
    required this.total,
    required this.hadir,
    required this.sakit,
    required this.izin,
    required this.alpa,
    required this.belumAbsen,
  });

  int get recorded => total - belumAbsen;

  factory AttendanceSummary.fromJson(Map<String, dynamic> json) {
    int n(String key) => (json[key] as num?)?.toInt() ?? 0;
    return AttendanceSummary(
      total: n('total_students'),
      hadir: n('hadir'),
      sakit: n('sakit'),
      izin: n('izin'),
      alpa: n('alpa'),
      belumAbsen: n('belum_absen'),
    );
  }
}

class TeacherSchedule {
  /// Konfirmasi mulai mengajar dibuka sekian menit sebelum jam mulai.
  static const startEarlyMinutes = 15;

  final int id;
  final int classId;
  final String className;
  final int subjectId;
  final String subjectName;
  final String dayOfWeek;
  final String startTime; // Format "HH:mm" dari backend
  final String endTime;

  // Hanya terisi bila jadwal diminta dengan ?date= (jadwal hari ini).
  final bool isSubstitute;
  final String? originalTeacherName;
  final String? substituteTeacherName;
  final TeacherPresence presence;
  final String? confirmedAt; // "07:28:40"
  final AttendanceSummary? summary;
  final LessonCancellation? cancellation; // Juga terisi untuk jadwal mingguan (?week=).

  const TeacherSchedule({
    required this.id,
    required this.classId,
    required this.className,
    required this.subjectId,
    required this.subjectName,
    required this.dayOfWeek,
    required this.startTime,
    required this.endTime,
    this.isSubstitute = false,
    this.originalTeacherName,
    this.substituteTeacherName,
    this.presence = TeacherPresence.notConfirmed,
    this.confirmedAt,
    this.summary,
    this.cancellation,
  });

  factory TeacherSchedule.fromJson(Map<String, dynamic> json) {
    return TeacherSchedule(
      id: json['id'] as int,
      classId: json['class_id'] as int,
      className: json['class_name'] as String? ?? '-',
      subjectId: json['subject_id'] as int,
      subjectName: json['subject_name'] as String? ?? '-',
      dayOfWeek: json['day_of_week'] as String? ?? '',
      startTime: json['start_time'] as String,
      endTime: json['end_time'] as String,
      isSubstitute: json['is_substitute'] == true,
      originalTeacherName: json['original_teacher_name'] as String?,
      substituteTeacherName: json['substitute_teacher_name'] as String?,
      presence: TeacherPresence.fromApi(json['teacher_attendance_status'] as String?),
      confirmedAt: json['confirmed_at'] as String?,
      summary: json['attendance_summary'] is Map<String, dynamic>
          ? AttendanceSummary.fromJson(json['attendance_summary'] as Map<String, dynamic>)
          : null,
      cancellation: LessonCancellation.fromJson(json['exception']),
    );
  }

  int get startMinutes => _toMinutes(startTime);
  int get endMinutes => _toMinutes(endTime);
  int get durationMinutes => endMinutes - startMinutes;

  // Tampilan jam ala Indonesia: "07.00 - 08.30"
  String get timeRange =>
      '${startTime.replaceAll(':', '.')} - ${endTime.replaceAll(':', '.')}';

  /// Ditiadakan hari itu (libur/jam kosong).
  bool get isCancelled => cancellation != null;

  /// Guru sudah menekan "Konfirmasi Mulai Mengajar".
  bool get isStarted => confirmedAt != null;

  /// Jadwal milik guru ini, tapi hari ini diajar guru pengganti.
  bool get handedOver => !isSubstitute && presence == TeacherPresence.substituted;

  bool isStartWindowOpen(DateTime now) {
    final minutes = now.hour * 60 + now.minute;
    return minutes >= startMinutes - startEarlyMinutes && minutes <= endMinutes;
  }

  /// "06.45": jam tombol Konfirmasi Mulai Mengajar bisa ditekan.
  String get startWindowOpensAt {
    final m = startMinutes - startEarlyMinutes;
    return '${(m ~/ 60).toString().padLeft(2, '0')}.${(m % 60).toString().padLeft(2, '0')}';
  }

  bool canReportUnavailable(DateTime now) =>
      !isSubstitute && !isStarted && !handedOver && !isCancelled && now.hour * 60 + now.minute <= endMinutes;

  ScheduleStatus statusAt(DateTime now) {
    final nowMinutes = now.hour * 60 + now.minute;
    if (nowMinutes < startMinutes) return ScheduleStatus.upcoming;
    if (nowMinutes < endMinutes) return ScheduleStatus.ongoing;
    return ScheduleStatus.finished;
  }

  static int _toMinutes(String time) {
    final parts = time.split(':');
    return int.parse(parts[0]) * 60 + int.parse(parts[1]);
  }
}
