import 'package:flutter/widgets.dart';

import '../admin/screens/admin_home_screen.dart';
import '../parent/screens/parent_home_screen.dart';
import '../teacher/screens/teacher_home_screen.dart';
import 'providers/auth_provider.dart';
import 'screens/force_change_password_screen.dart';
import 'screens/login_screen.dart';

/// Tujuan setelah splash, login, atau ganti sandi awal. Dipisah dari UI supaya
/// mudah dites dan aturannya sama di ketiga tempat itu.
enum StartDestination { login, changePassword, teacherHome, parentHome, adminHome }

StartDestination startDestinationFor({
  required bool isLoggedIn,
  required String? role,
  bool mustChangePassword = false,
}) {
  if (!isLoggedIn) return StartDestination.login;
  final home = switch (role) {
    'teacher' => StartDestination.teacherHome,
    'parent' => StartDestination.parentHome,
    'admin' => StartDestination.adminHome,
    _ => StartDestination.login, // Peran tak dikenal: minta login ulang.
  };
  if (home == StartDestination.login) return home;
  return mustChangePassword ? StartDestination.changePassword : home;
}

StartDestination startDestinationOf(AuthProvider auth) => startDestinationFor(
  isLoggedIn: auth.isAuthenticated,
  role: auth.userRole,
  mustChangePassword: auth.mustChangePassword,
);

Widget screenFor(StartDestination destination) => switch (destination) {
  StartDestination.login => const LoginScreen(),
  StartDestination.changePassword => const ForceChangePasswordScreen(),
  StartDestination.teacherHome => const TeacherHomeScreen(),
  StartDestination.parentHome => const ParentHomeScreen(),
  StartDestination.adminHome => const AdminHomeScreen(),
};
