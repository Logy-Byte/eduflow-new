import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'core/constants.dart';
import 'state/auth_provider.dart';
import 'widgets/app_shell.dart';
import 'screens/login_screen.dart';
import 'screens/dashboard_screen.dart';
import 'screens/students_screen.dart';
import 'screens/teachers_screen.dart';
import 'screens/classes_screen.dart';
import 'screens/timetable_screen.dart';
import 'screens/attendance_screen.dart';
import 'screens/assignments_screen.dart';
import 'screens/exams_screen.dart';
import 'screens/fees_screen.dart';
import 'screens/library_screen.dart';
import 'screens/notices_screen.dart';
import 'screens/chat_screen.dart';
import 'screens/settings_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final authProvider = AuthProvider();
  await authProvider.init();

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: authProvider),
      ],
      child: const EduFlowApp(),
    ),
  );
}

class EduFlowApp extends StatelessWidget {
  const EduFlowApp({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();

    return MaterialApp(
      title: 'EduFlow — School & University OS',
      debugShowCheckedModeBanner: false,
      theme: AppConstants.themeFor(auth.accent, Brightness.light),
      darkTheme: AppConstants.themeFor(auth.accent, Brightness.dark),
      themeMode: auth.isDarkMode ? ThemeMode.dark : ThemeMode.light,
      home: auth.isAuthenticated ? const MainNavigationHub() : const LoginScreen(),
    );
  }
}

class MainNavigationHub extends StatefulWidget {
  const MainNavigationHub({super.key});

  @override
  State<MainNavigationHub> createState() => _MainNavigationHubState();
}

class _MainNavigationHubState extends State<MainNavigationHub> {
  int _selectedIndex = 0;

  void _onNavigate(int index) {
    setState(() => _selectedIndex = index);
  }

  @override
  Widget build(BuildContext context) {
    final List<Widget> screens = [
      DashboardScreen(onNavigate: _onNavigate), // 0
      const StudentsScreen(),                   // 1
      const TeachersScreen(),                   // 2
      const ClassesScreen(),                    // 3
      const TimetableScreen(),                  // 4
      const AttendanceScreen(),                 // 5
      const AssignmentsScreen(),                // 6
      const ExamsScreen(),                      // 7
      const FeesScreen(),                       // 8
      const LibraryScreen(),                    // 9
      const NoticesScreen(),                    // 10
      const ChatScreen(),                       // 11
      const SettingsScreen(),                   // 12
    ];

    final safeIndex = (_selectedIndex >= 0 && _selectedIndex < screens.length)
        ? _selectedIndex
        : 0;

    return AppShell(
      selectedIndex: safeIndex,
      onDestinationSelected: _onNavigate,
      child: screens[safeIndex],
    );
  }
}
