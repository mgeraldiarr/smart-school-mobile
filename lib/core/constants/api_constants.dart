class ApiConstants {
  // Alamat backend diatur saat run/build tanpa mengubah file ini, contoh:
  //   flutter run --dart-define=API_URL=https://nama-kamu.ngrok-free.dev/api
  //   flutter run --dart-define=API_URL=http://10.0.2.2:8000/api   (Android Emulator)
  //   flutter run --dart-define=API_URL=http://192.168.1.15:8000/api (HP di Wi-Fi yang sama)
  // Jika tidak diisi, memakai server bersama tim (ngrok).
  static const String baseUrl = String.fromEnvironment(
    'API_URL',
    defaultValue: 'https://untried-payday-dotted.ngrok-free.dev/api',
  );

  // 1. Auth & Password Reset
  // Login terpadu: satu kolom untuk NUPTK guru, NIS (wali), atau username admin.
  static const String login = '/auth/login';
  static const String forgotPassword = '/auth/forgot-password';
  static const String verifyOtp = '/auth/verify-otp';
  static const String resetPassword = '/auth/reset-password';
  static const String me = '/auth/me';
  static const String changePassword = '/auth/change-password';
  static const String logout = '/auth/logout';
  static const String profilePhoto = '/auth/profile-photo'; // POST multipart / DELETE
  static const String deviceToken = '/auth/device-token'; // Token push FCM: POST / DELETE

  // 2. Modul Guru (Presensi Wajah & Nilai)
  static const String faceScan = '/attendance/face-scan';
  static const String sessionAttendance = '/teacher/attendance/session';
  static const String manualAttendance = '/teacher/attendance/manual';
  static const String attendanceHistory = '/teacher/attendance/history';
  static const String teacherAttendanceStart = '/teacher/attendance/start';
  static const String teacherAttendanceCancelStart = '/teacher/attendance/cancel-start';
  static const String teacherAttendanceUnavailable = '/teacher/attendance/unavailable';
  static const String faceEmbeddings = '/teacher/attendance/face-embeddings';
  static const String teacherSchedules = '/teacher/schedules';
  static const String teacherProfile = '/teacher/profile';
  static const String teacherGrades = '/teacher/grades';
  static String teacherGrade(int id) => '/teacher/grades/$id';
  static String classStudents(int classId) =>
      '/teacher/classes/$classId/students';

  // 3. Modul Orang Tua
  static const String studentStatus = '/parent/student-status';
  static const String studentGrades = '/parent/student-grades';
  static const String attendanceRecap = '/parent/attendance-recap';
  static const String parentSchedules = '/parent/schedules';
  static const String parentTeachers = '/parent/teachers';

  // Tanya Guru (guru & wali)
  static const String questions = '/questions';
  static String question(int id) => '/questions/$id';
  static String questionMessages(int id) => '/questions/$id/messages';
  static String questionClose(int id) => '/questions/$id/close';

  // 4. Notifikasi (guru & wali)
  static const String notifications = '/notifications';
  static const String notificationsReadAll = '/notifications/read-all';
  static String notificationRead(int id) => '/notifications/$id/read';
  static String notification(int id) => '/notifications/$id';

  // 5. Admin di aplikasi (hanya pendaftaran wajah)
  static const String adminClasses = '/admin/classes';
  static String adminClassStudents(int classId) =>
      '/admin/classes/$classId/students';
  static String adminFaceEnrollment(int studentId) =>
      '/admin/students/$studentId/face-enrollment';
}
