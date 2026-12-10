import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';

import 'core/constants/app_colors.dart';
import 'core/services/push_service.dart';
import 'core/widgets/realtime_listener.dart';
import 'features/admin/providers/admin_provider.dart';
import 'features/auth/providers/auth_provider.dart';
import 'features/auth/screens/splash_screen.dart';
import 'features/notifications/providers/notification_provider.dart';
import 'features/parent/providers/parent_provider.dart';
import 'features/questions/providers/question_provider.dart';
import 'features/teacher/providers/grade_provider.dart';
import 'features/teacher/providers/teacher_provider.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Nama hari & bulan berbahasa Indonesia untuk DateFormat
  await initializeDateFormatting('id_ID');
  await PushService.instance.init(); // Tanpa google-services.json: push dilewati.
  runApp(const SmartSchoolApp());
}

class SmartSchoolApp extends StatelessWidget {
  const SmartSchoolApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AuthProvider()),
        ChangeNotifierProvider(create: (_) => TeacherProvider()),
        ChangeNotifierProvider(create: (_) => AdminProvider()),
        ChangeNotifierProvider(create: (_) => GradeProvider()),
        ChangeNotifierProvider(create: (_) => ParentProvider()),
        ChangeNotifierProvider(create: (_) => NotificationProvider()),
        ChangeNotifierProvider(create: (_) => QuestionProvider()),
      ],
      child: MaterialApp(
        title: 'Smart School',
        scaffoldMessengerKey: RealtimeListener.messengerKey,
        // Ukuran huruf mengikuti pengaturan HP, dibatasi 1,3x supaya tata letak tidak rusak.
        builder: (context, child) => MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.3,
          child: RealtimeListener(child: child ?? const SizedBox.shrink()),
        ),
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          useMaterial3: true,
          scaffoldBackgroundColor: AppColors.background,
          colorScheme: ColorScheme.fromSeed(
            seedColor: AppColors.primary,
            primary: AppColors.primary,
            secondary: AppColors.primaryBlue,
            surface: AppColors.surface,
          ),
          textTheme: GoogleFonts.poppinsTextTheme(Theme.of(context).textTheme),
          appBarTheme: const AppBarTheme(
            backgroundColor: Colors.white,
            elevation: 0,
            scrolledUnderElevation: 0,
            iconTheme: IconThemeData(color: AppColors.textDark),
          ),
        ),
        home: const SplashScreen(),
      ),
    );
  }
}
