import 'package:intl/intl.dart';

/// Tanya Guru (kontrak API §5a): percakapan wali dan guru tentang satu anak.

enum QuestionStatus {
  waiting('Menunggu'),
  answered('Dijawab'),
  closed('Selesai');

  final String apiValue;
  const QuestionStatus(this.apiValue);

  static QuestionStatus fromApi(String? value) =>
      values.firstWhere((s) => s.apiValue == value, orElse: () => waiting);

  /// Guru perlu tahu mana yang menunggu dirinya, wali mana yang sudah dijawab.
  String labelFor({required bool teacher}) => switch (this) {
    waiting => teacher ? 'Perlu dibalas' : 'Menunggu balasan',
    answered => teacher ? 'Sudah dibalas' : 'Dijawab',
    closed => 'Selesai',
  };
}

class QuestionMessage {
  final int id;
  final bool fromTeacher;
  final String body;
  final DateTime createdAt;

  const QuestionMessage({
    required this.id,
    required this.fromTeacher,
    required this.body,
    required this.createdAt,
  });

  factory QuestionMessage.fromJson(Map<String, dynamic> json) => QuestionMessage(
    id: (json['id'] as num).toInt(),
    fromTeacher: json['sender'] == 'teacher',
    body: json['body']?.toString() ?? '',
    createdAt: DateTime.parse(json['created_at'] as String),
  );
}

class Question {
  final int id;
  final String topic;
  final QuestionStatus status;
  final String studentName;
  final String className;
  final String teacherName;
  final String parentName;
  final String lastMessage;
  final DateTime lastMessageAt;
  final int unreadCount;

  /// Hanya terisi dari detail (GET /questions/{id}).
  final List<QuestionMessage> messages;

  const Question({
    required this.id,
    required this.topic,
    required this.status,
    required this.studentName,
    required this.className,
    required this.teacherName,
    required this.parentName,
    required this.lastMessage,
    required this.lastMessageAt,
    this.unreadCount = 0,
    this.messages = const [],
  });

  bool get isClosed => status == QuestionStatus.closed;

  /// Nama lawan bicara.
  String otherName({required bool teacher}) => teacher ? parentName : teacherName;

  factory Question.fromJson(Map<String, dynamic> json) {
    final student = json['student'] as Map<String, dynamic>? ?? const {};
    return Question(
      id: (json['id'] as num).toInt(),
      topic: json['topic']?.toString() ?? '-',
      status: QuestionStatus.fromApi(json['status']?.toString()),
      studentName: student['name']?.toString() ?? '-',
      className: student['class']?.toString() ?? '-',
      teacherName: (json['teacher'] as Map?)?['name']?.toString() ?? '-',
      parentName: (json['parent'] as Map?)?['name']?.toString() ?? '-',
      lastMessage: json['last_message']?.toString() ?? '',
      lastMessageAt: DateTime.parse(json['last_message_at'] as String),
      unreadCount: (json['unread_count'] as num?)?.toInt() ?? 0,
      messages: [
        for (final m in json['messages'] as List<dynamic>? ?? const [])
          QuestionMessage.fromJson(m as Map<String, dynamic>),
      ],
    );
  }
}

/// Guru yang boleh ditanya tentang seorang anak.
class AskableTeacher {
  final int id;
  final String name;
  final bool isHomeroom;
  final List<String> subjects;

  const AskableTeacher({
    required this.id,
    required this.name,
    required this.isHomeroom,
    required this.subjects,
  });

  /// "Wali kelas • Matematika, IPA".
  String get role => [if (isHomeroom) 'Wali kelas', if (subjects.isNotEmpty) subjects.join(', ')].join(' • ');

  factory AskableTeacher.fromJson(Map<String, dynamic> json) => AskableTeacher(
    id: (json['id'] as num).toInt(),
    name: json['name']?.toString() ?? '-',
    isHomeroom: json['is_homeroom'] == true,
    subjects: [for (final s in json['subjects'] as List<dynamic>? ?? const []) s.toString()],
  );
}

/// Guru dan topik untuk formulir pertanyaan baru.
class AskOptions {
  final List<AskableTeacher> teachers;
  final List<String> topics;

  const AskOptions({required this.teachers, required this.topics});

  factory AskOptions.fromJson(Map<String, dynamic> json) => AskOptions(
    teachers: [
      for (final t in json['teachers'] as List<dynamic>? ?? const [])
        AskableTeacher.fromJson(t as Map<String, dynamic>),
    ],
    topics: [for (final t in json['topics'] as List<dynamic>? ?? const []) t.toString()],
  );
}

/// "09.30" untuk hari ini, selain itu "9 Des". Keduanya waktu lokal HP.
String questionTimeLabel(DateTime time, DateTime now) {
  final local = time.toLocal();
  final sameDay = local.year == now.year && local.month == now.month && local.day == now.day;
  return DateFormat(sameDay ? 'HH.mm' : 'd MMM', 'id_ID').format(local);
}
