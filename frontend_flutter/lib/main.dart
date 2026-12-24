import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'core/constants.dart';
import 'state/auth_provider.dart';
import 'state/hierarchy_provider.dart';
import 'widgets/app_shell.dart';
import 'widgets/theme_mode_reveal.dart';
import 'screens/welcome_screen.dart';
import 'screens/login_screen.dart';
import 'screens/reset_password_screen.dart';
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
import 'screens/staff_operations_screen.dart';
import 'screens/student_services_screen.dart';
import 'screens/platform_governance_screen.dart';
import 'screens/communications_screen.dart';
import 'screens/promotions_screen.dart';
import 'screens/holidays_events_screen.dart';
import 'screens/inter_school_events_screen.dart';
import 'screens/transport_screen.dart';
import 'screens/hostel_screen.dart';
import 'screens/grade_scales_screen.dart';
import 'screens/revaluations_screen.dart';
import 'screens/transcript_screen.dart';
import 'screens/attendance_corrections_screen.dart';
import 'screens/health_records_screen.dart';
import 'screens/achievements_screen.dart';
import 'screens/inventory_screen.dart';
import 'screens/saved_reports_screen.dart';
import 'screens/programmes_screen.dart';
import 'screens/bells_screen.dart';
import 'screens/api_keys_screen.dart';
import 'screens/campus_gate_screen.dart';
import 'screens/campus_ops_screen.dart';
import 'screens/compliance_screen.dart';
import 'screens/board_import_screen.dart';
import 'screens/public_application_screen.dart';
import 'screens/public_certificate_screen.dart';
import 'screens/accounting_screen.dart';
import 'screens/admissions_screen.dart';
import 'screens/id_cards_screen.dart';
import 'screens/guardians_screen.dart';
import 'screens/backups_screen.dart';
import 'screens/library_scan_screen.dart';
import 'screens/recruitment_screen.dart';
import 'screens/staff_documents_screen.dart';
import 'screens/concessions_screen.dart';
import 'screens/substitution_screen.dart';
import 'screens/report_cards_screen.dart';
import 'screens/mfa_screen.dart';
import 'screens/push_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final authProvider = AuthProvider();
  try {
    // A slow or unreachable backend must never leave the app stuck on the
    // browser's loading screen: boot anyway and let the screens report errors.
    await authProvider.init().timeout(const Duration(seconds: 10));
  } catch (_) {
    // Ignored on purpose - the login screen is still usable.
  }

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: authProvider),
        ChangeNotifierProvider(create: (_) => HierarchyProvider()),
      ],
      child: const EduFlowApp(),
    ),
  );
}

class EduFlowApp extends StatelessWidget {
  const EduFlowApp({
    super.key,
    this.showWelcome = false,
    this.previewCredentials,
  });
  final bool showWelcome;
  final ({String email, String password})? previewCredentials;

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();

    final dark = auth.isDarkMode;
    return ThemeModeReveal(
      dark: dark,
      builder: (context, revealing) => MaterialApp(
        title: 'EduFlow — School & University OS',
        debugShowCheckedModeBanner: false,
        theme: AppConstants.themeFor(auth.accent, Brightness.light),
        darkTheme: AppConstants.themeFor(auth.accent, Brightness.dark),
        themeMode: dark ? ThemeMode.dark : ThemeMode.light,
        // The radial reveal is the only transition during a theme toggle.
        // Other appearance changes retain MaterialApp's normal interpolation.
        themeAnimationDuration: revealing
            ? Duration.zero
            : const Duration(milliseconds: 200),
        home: AppStartupScreen(
          showWelcome: showWelcome,
          previewCredentials: previewCredentials,
        ),
      ),
    );
  }
}

class AppStartupScreen extends StatefulWidget {
  const AppStartupScreen({
    super.key,
    this.showWelcome = false,
    this.previewCredentials,
  });
  final bool showWelcome;
  final ({String email, String password})? previewCredentials;

  @override
  State<AppStartupScreen> createState() => _AppStartupScreenState();
}

class _AppStartupScreenState extends State<AppStartupScreen> {
  bool _welcomeComplete = false;
  bool _wasAuthenticated = false;
  bool _resetHandled = false;

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();

    // A public admission link carries the school's slug, either as
    // /apply/<slug> or as ?apply=<slug>. It must work signed out, so it is
    // checked before any authenticated path.
    final publicSlug = _publicApplicationSlug();
    if (publicSlug != null && publicSlug.isNotEmpty) {
      return PublicApplicationScreen(slug: publicSlug);
    }

    // A certificate carries a verification code, either as /verify/<code> or as
    // ?verify=<code>. The person checking it is a bank, an employer or another
    // school, so it must work signed out and is checked before any auth path.
    final verifyCode = _certificateVerifyCode();
    if (verifyCode != null && verifyCode.isNotEmpty) {
      return PublicCertificateScreen(code: verifyCode);
    }

    final resetToken = Uri.base.queryParameters['reset_token'];
    if (resetToken != null && resetToken.isNotEmpty && !_resetHandled) {
      return ResetPasswordScreen(
        token: resetToken,
        onDone: () => setState(() => _resetHandled = true),
      );
    }

    if (auth.isAuthenticated) {
      _wasAuthenticated = true;
      _welcomeComplete = true;
      final scope = (auth.user?.id, auth.org?.id, auth.activeCampusId);
      // A new workspace must never display the previous campus's cached API
      // data during its first frame or inherit a stale in-flight refresh.
      HierarchyProvider.maybeOf(context, listen: false)?.syncRemoteScope(scope);
      return MainNavigationHub(key: ValueKey(scope));
    }

    if (_wasAuthenticated) {
      HierarchyProvider.maybeOf(
        context,
        listen: false,
      )?.syncRemoteScope('signed-out');
      _wasAuthenticated = false;
      _welcomeComplete = true;
    }

    // No unauthenticated path may mount the workspace. A valid, verified
    // session is the only way to reach the dashboard.
    if (widget.showWelcome &&
        !_welcomeComplete &&
        !AppConstants.isTenantScopedDomain) {
      return WelcomeScreen(
        onContinue: () => setState(() => _welcomeComplete = true),
      );
    }
    return LoginScreen(
      startAtForm: true,
      previewCredentials: widget.previewCredentials,
    );
  }
}

/// The verification code a public certificate link carries, if this page is one.
String? _certificateVerifyCode() {
  final query = Uri.base.queryParameters['verify'];
  if (query != null && query.trim().isNotEmpty) return query.trim();
  final segments = Uri.base.pathSegments;
  if (segments.length >= 2 && segments.first.toLowerCase() == 'verify') {
    return segments[1].trim();
  }
  return null;
}

/// The school slug a public admission link names, if this page is one.
String? _publicApplicationSlug() {
  final query = Uri.base.queryParameters['apply'];
  if (query != null && query.trim().isNotEmpty) return query.trim().toLowerCase();
  final segments = Uri.base.pathSegments;
  if (segments.length >= 2 && segments.first.toLowerCase() == 'apply') {
    return segments[1].trim().toLowerCase();
  }
  return null;
}

class MainNavigationHub extends StatefulWidget {
  const MainNavigationHub({super.key});

  @override
  State<MainNavigationHub> createState() => _MainNavigationHubState();
}

class _MainNavigationHubState extends State<MainNavigationHub> {
  late final List<int> _navigationStack;
  late final Map<int, Widget> _screenCache;
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  bool _isDrawerOpen = false;

  @override
  void initState() {
    super.initState();
    _navigationStack = [0];
    _screenCache = {0: _screenFor(0)};
  }

  void _onNavigate(int index) {
    if (index < 0 || index >= AppShell.destinations.length) return;
    if (index == _navigationStack.last) return;

    setState(() {
      _navigationStack.add(index);
      // Preserve back history as tiny route IDs, not a new mounted screen
      // tree for every tab tap. Each visited destination has one instance.
      // Repeated visits retain drafts and scroll; hidden tickers are muted.
      _screenCache.putIfAbsent(index, () => _screenFor(index));
    });
  }

  void _onBack() {
    if (_navigationStack.length <= 1) return;
    setState(() {
      final removed = _navigationStack.removeLast();
      if (removed != 0 && !_navigationStack.contains(removed)) {
        _screenCache.remove(removed);
      }
    });
  }

  void _onDrawerChanged(bool isOpen) {
    if (_isDrawerOpen == isOpen) return;
    setState(() => _isDrawerOpen = isOpen);
  }

  Widget _screenFor(int index) {
    switch (index) {
      case 0:
        return DashboardScreen(onNavigate: _onNavigate);
      case 1:
        return const StudentsScreen();
      case 2:
        return const TeachersScreen();
      case 3:
        return const ClassesScreen();
      case 4:
        return const TimetableScreen();
      case 5:
        return const AttendanceScreen();
      case 6:
        return const AssignmentsScreen();
      case 7:
        return const ExamsScreen();
      case 8:
        return const FeesScreen();
      case 9:
        return const LibraryScreen();
      case 10:
        return const NoticesScreen();
      case 11:
        return const ChatScreen();
      case 12:
        return const SettingsScreen();
      case 13:
        return const StaffOperationsScreen();
      case 14:
        return const StudentServicesScreen();
      case 15:
        return const PlatformGovernanceScreen();
      case 16:
        return const CommunicationsScreen();
      case 17:
        return const PromotionsScreen();
      case 18:
        return const HolidaysEventsScreen(mode: 'holidays');
      case 19:
        return const HolidaysEventsScreen(mode: 'events');
      case 20:
        return const InterSchoolEventsScreen();
      case 21:
        return const TransportScreen();
      case 22:
        return const HostelScreen();
      case 23:
        return const GradeScalesScreen();
      case 24:
        return const RevaluationsScreen();
      case 25:
        return const TranscriptScreen();
      case 26:
        return const AttendanceCorrectionsScreen();
      case 27:
        return const HealthRecordsScreen();
      case 28:
        return const AchievementsScreen();
      case 29:
        return const InventoryScreen();
      case 30:
        return const SavedReportsScreen();
      case 31:
        return const ProgrammesScreen();
      case 32:
        return const BellsScreen();
      case 33:
        return const ApiKeysScreen();
      case 34:
        return const MfaScreen();
      case 35:
        return const PushScreen();
      case 36:
        return const CampusGateScreen();
      case 37:
        return const CampusOpsScreen();
      case 38:
        return const ComplianceScreen();
      case 39:
        return const ReportCardsScreen();
      case 40:
        return const BoardImportScreen();
      case 41:
        return const SubstitutionScreen();
      case 42:
        return const ConcessionsScreen();
      case 43:
        return const AccountingScreen();
      case 44:
        return const StaffDocumentsScreen();
      case 45:
        return const RecruitmentScreen();
      case 46:
        return const LibraryScanScreen();
      case 47:
        return const GuardiansScreen();
      case 48:
        return const AdmissionsScreen();
      case 49:
        return const IdCardsScreen();
      case 50:
        return const BackupsScreen();
      default:
        return DashboardScreen(onNavigate: _onNavigate);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope<Object?>(
      canPop: _navigationStack.length == 1 && !_isDrawerOpen,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_isDrawerOpen) {
          _scaffoldKey.currentState?.closeDrawer();
        } else if (_navigationStack.length > 1) {
          _onBack();
        }
      },
      child: AppShell(
        selectedIndex: _navigationStack.last,
        onDestinationSelected: _onNavigate,
        scaffoldKey: _scaffoldKey,
        onDrawerChanged: _onDrawerChanged,
        // A full-screen opacity transition creates an extra compositor layer
        // and competes with the dock on slower GPUs. Render the destination
        // immediately; the dock and small controls provide local motion.
        child: Stack(
          fit: StackFit.expand,
          children: [
            for (final entry in _screenCache.entries)
              Offstage(
                key: ValueKey('workspace-route-${entry.key}'),
                offstage: entry.key != _navigationStack.last,
                child: TickerMode(
                  enabled: entry.key == _navigationStack.last,
                  child: ExcludeFocus(
                    excluding: entry.key != _navigationStack.last,
                    child: HeroMode(
                      enabled: entry.key == _navigationStack.last,
                      child: RepaintBoundary(child: entry.value),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
