import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:eduflow_app/core/constants.dart';
import 'package:eduflow_app/state/auth_provider.dart';
import 'package:eduflow_app/state/hierarchy_provider.dart';
import 'package:eduflow_app/widgets/app_shell.dart';
import 'package:eduflow_app/widgets/dashboard_campus_environment.dart';
import 'package:eduflow_app/widgets/dashboard_reference_scene.dart';
import 'package:eduflow_app/screens/students_screen.dart';
import 'package:eduflow_app/screens/communications_screen.dart';
import 'package:eduflow_app/screens/settings_screen.dart';
import '../tool/design_preview.dart'
    show
        previewStressFixtureResponse,
        previewStressHierarchyProvider,
        previewStressReset,
        previewStressUseRole;

class _Owner extends AuthProvider {
  @override
  bool get isAuthenticated => true;
  @override
  bool hasPermission(String _) => true;
  @override
  OrgProfile? get org => OrgProfile(
      id: 1,
      name: 'Northfield Academy (Sample)',
      slug: 'design-preview',
      institutionType: 'k12_school',
      currency: 'INR',
      timezone: 'Asia/Kolkata',
      subscriptionStatus: 'trial',
      planName: 'Preview');
  @override
  UserProfile? get user => UserProfile(
      id: 1,
      email: 'sample@example.invalid',
      fullName: 'Alex Morgan',
      userType: 'staff',
      roleName: 'Administrator',
      roleKey: 'owner',
      permissions: []);
}

final _frame = GlobalKey();
Future<void> _capture(WidgetTester t, String name) async {
  final path = Platform.environment['R26_FRAME_DIR'];
  if (path == null) return;
  final boundary =
      _frame.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await t.runAsync(() async {
    final bitmap = await boundary.toImage(pixelRatio: 1.5);
    final bytes = await bitmap.toByteData(format: ui.ImageByteFormat.png);
    await File('$path/$name.png').writeAsBytes(bytes!.buffer.asUint8List());
    bitmap.dispose();
  });
}

Widget _host(String? destination, Widget page, bool dark) => MultiProvider(
      providers: [
        ChangeNotifierProvider<AuthProvider>(create: (_) => _Owner()),
        ChangeNotifierProvider<HierarchyProvider>(
            create: (_) => previewStressHierarchyProvider()),
      ],
      child: RepaintBoundary(
          key: _frame,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: dark ? AppConstants.darkTheme : AppConstants.lightTheme,
            home: destination == null
                ? page
                : AppShell(
                    selectedIndex: AppShell.destinations
                        .indexWhere((i) => i.title == destination),
                    onDestinationSelected: (_) {},
                    scaffoldKey: GlobalKey<ScaffoldState>(),
                    onDrawerChanged: (_) {},
                    child: page,
                  ),
          )),
    );
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final loader = FontLoader(AppConstants.uiFontFamily);
    for (final weight in [400, 500, 600, 700, 800, 900]) {
      loader.addFont(rootBundle.load('assets/fonts/Nunito-$weight.ttf'));
    }
    await loader.load();
  });
  for (final dark in [false, true]) {
    testWidgets(
        'render actual Flutter welcome and details for frame review dark=$dark',
        (t) async {
      t.view.physicalSize = const Size(390, 844);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      previewStressReset();
      previewStressUseRole('owner');
      addTearDown(previewStressReset);
      await http.runWithClient(() async {
        await t.pumpWidget(_host(
            null,
            Scaffold(
                body: Builder(
                    builder: (context) => DashboardCampusEnvironment(
                          name: 'Alex Morgan',
                          role: 'Your Campus Dashboard',
                          now: DateTime(2026, 12, 24, 8),
                        ))),
            dark));
        await t.runAsync(() async {
          for (final image in DashboardReferenceScene.providersFor(
              DateTime(2026, 12, 24, 8), dark)) {
            await precacheImage(image, _frame.currentContext!);
          }
        });
        await t.pumpAndSettle();
        await _capture(t, 'welcome-$dark');
        await t.pumpWidget(const SizedBox.shrink());
        await t.pumpWidget(_host('Students', const StudentsScreen(), dark));
        await t.pumpAndSettle();
        final list = find.byType(ListView).first;
        await t.drag(list, const Offset(0, -280));
        await t.pump(const Duration(milliseconds: 160));
        await _capture(t, 'students-scroll-$dark');
        await t.pumpWidget(const SizedBox.shrink());
        await t.pumpWidget(
            _host('Communications', const CommunicationsScreen(), dark));
        await t.pumpAndSettle();
        final record = find.textContaining('@example.invalid').first;
        await t.ensureVisible(record);
        await t.tap(record);
        await t.pumpAndSettle();
        expect(find.text('Dispatch details'), findsOneWidget);
        await _capture(t, 'dispatch-$dark');
        await t.pumpWidget(const SizedBox.shrink());
        await t.pumpWidget(_host('Settings', const SettingsScreen(), dark));
        await t.pumpAndSettle();
        final profile = find.text('Institution Profile').first;
        await t.ensureVisible(profile);
        await t.tap(profile);
        await t.pumpAndSettle();
        expect(find.text('K–12 school'), findsOneWidget);
        await _capture(t, 'institution-$dark');
        expect(t.takeException(), isNull);
      }, () => MockClient(previewStressFixtureResponse));
    });
  }
}
