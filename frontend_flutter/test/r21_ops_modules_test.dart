import 'dart:convert';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:eduflow_app/core/constants.dart';
import 'package:eduflow_app/state/auth_provider.dart';
import 'package:eduflow_app/widgets/eduflow_form_sheet.dart';
import 'package:eduflow_app/widgets/eduflow_module_scaffold.dart';
import 'package:eduflow_app/widgets/module_directory_row.dart';
import 'package:eduflow_app/screens/bells_screen.dart';
import 'package:eduflow_app/screens/programmes_screen.dart';
import 'package:eduflow_app/screens/saved_reports_screen.dart';
import 'package:eduflow_app/screens/api_keys_screen.dart';
import 'package:eduflow_app/screens/mfa_screen.dart';
import 'package:eduflow_app/screens/push_screen.dart';
import 'package:eduflow_app/screens/campus_gate_screen.dart';
import 'package:eduflow_app/screens/campus_ops_screen.dart';
import 'package:eduflow_app/screens/compliance_screen.dart';
import 'package:eduflow_app/screens/report_cards_screen.dart';
import 'package:eduflow_app/screens/board_import_screen.dart';

class _Owner extends AuthProvider {
  @override
  bool hasPermission(String _) => true;
}

class _CsvPicker extends FilePicker {
  @override
  Future<FilePickerResult?> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    bool allowCompression = true,
    int compressionQuality = 30,
    bool allowMultiple = false,
    bool withData = false,
    bool withReadStream = false,
    bool lockParentWindow = false,
    bool readSequential = false,
  }) async {
    expect(allowedExtensions, ['csv']);
    expect(withData, true);
    final bytes = Uint8List.fromList(utf8.encode(
        'admission_number,subject,max_marks,marks_obtained\nA27,Math,100,95'));
    return FilePickerResult([
      PlatformFile(name: 'board-results.csv', size: bytes.length, bytes: bytes)
    ]);
  }
}

Widget _shell(Widget screen, bool dark) => ChangeNotifierProvider<AuthProvider>(
      create: (_) => _Owner(),
      child: MaterialApp(
        theme: dark ? AppConstants.darkTheme : AppConstants.lightTheme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            disableAnimations: true,
          ),
          child: child!,
        ),
        home: screen,
      ),
    );

void _size(WidgetTester t, double width) {
  t.view.physicalSize = Size(width, 880);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
}

http.Response _response(Object data) => http.Response(jsonEncode(data), 200,
    headers: {'content-type': 'application/json'});

Object _fixture(http.Request r, {bool mfaEnabled = false}) {
  final path = r.url.path;
  if (path.endsWith('/mfa/status')) {
    return {'enabled': mfaEnabled, 'recovery_codes_left': 8};
  }
  if (path.endsWith('/mfa/setup'))
    return {'secret': 'MOCK_SETUP_KEY', 'otpauth_url': 'otpauth://test'};
  if (path.endsWith('/mfa/enable'))
    return {
      'recovery_codes': ['MOCK-RECOVERY']
    };
  if (path.endsWith('/mfa/recovery-codes'))
    return {
      'recovery_codes': ['MOCK-REGENERATED']
    };
  if (path.endsWith('/api-keys') && r.method == 'POST')
    return {'api_key': 'MOCK_TEST_KEY'};
  if (path.endsWith('/api-keys'))
    return [
      {
        'id': 1,
        'name': 'Accounts import integration',
        'prefix': 'MOCK',
        'revoked': false
      }
    ];
  if (path.endsWith('/webhooks'))
    return [
      {
        'id': 1,
        'url': 'https://example.invalid/webhook',
        'events': ['fees.payment_recorded']
      }
    ];
  if (path.endsWith('/push/status')) return {'configured': false, 'devices': 1};
  if (path.endsWith('/push/devices'))
    return [
      {'id': 1, 'platform': 'android', 'token_tail': 'MOCK'}
    ];
  if (path.endsWith('/report-cards/students/1/data'))
    return {
      'school': {'name': 'Example School'},
      'student': {'name': 'Example Student', 'class_name': 'Class 10'},
      'exam': {'name': 'Term one'},
      'subjects': [
        {
          'subject': 'Mathematics',
          'marks_obtained': 95,
          'max_marks': 100,
          'grade_letter': 'A',
          'passed': true
        }
      ],
      'total_obtained': 95,
      'total_max': 100,
      'result': 'pass',
      'percentage': 95
    };
  if (path.endsWith('/report-cards/students/1'))
    return {
      'terms': [
        {'exam_id': 4, 'name': 'Term one'}
      ]
    };
  if (path.endsWith('/students'))
    return [
      {
        'id': 1,
        'full_name': 'Example Student',
        'class_name': 'Class 10',
        'roll_number': '27'
      }
    ];
  if (path.endsWith('/users'))
    return [
      {'id': 2, 'full_name': 'Example Teacher'}
    ];
  if (path.endsWith('/classes'))
    return [
      {'id': 3, 'name': 'Class 10', 'section': 'A'}
    ];
  if (path.endsWith('/campus/visitors'))
    return [
      {
        'id': 1,
        'visitor_name': 'Example Visitor',
        'purpose': 'Parent meeting',
        'status': 'in'
      }
    ];
  if (path.endsWith('/campus/incidents'))
    return [
      {
        'id': 4,
        'student_name': 'Example Student',
        'student_id': 1,
        'severity': 'minor',
        'status': 'open',
        'category': 'Uniform'
      }
    ];
  if (path.endsWith('/campus/ptm/slots'))
    return [
      {
        'id': 1,
        'student_name': 'Example Student',
        'teacher_name': 'Example Teacher',
        'start_time': '09:00',
        'end_time': '09:15',
        'status': 'requested'
      }
    ];
  if (path.endsWith('/campus/surveys'))
    return [
      {
        'id': 1,
        'title': 'Survey example',
        'audience': 'parents',
        'response_count': 0
      }
    ];
  if (path.endsWith('/programmes'))
    return [
      {'id': 1, 'name': 'Bachelor of Science', 'duration_semesters': 6}
    ];
  if (path.endsWith('/saved-reports'))
    return [
      {
        'id': 1,
        'name': 'Attendance summary',
        'report_type': 'students',
        'filters': {}
      }
    ];
  if (path.endsWith('/bells/schedules'))
    return [
      {'id': 1, 'name': 'School hours', 'periods': []}
    ];
  if (path.endsWith('/bells/rotations'))
    return [
      {'id': 1, 'name': 'Weekly timetable'}
    ];
  if (path.contains('/compliance/udise/'))
    return {
      'udise_code': '12345',
      'state': 'Andhra Pradesh',
      'school_category': 2
    };
  return [];
}

Finder _inSheet(Finder finder) =>
    find.descendant(of: find.byType(EduFlowFormSheet), matching: finder);
Future<void> _openFab(WidgetTester t) async {
  await t.tap(find.byType(FloatingActionButton).first);
  await t.pumpAndSettle();
  expect(find.byType(EduFlowFormSheet), findsOneWidget);
  expect(t.takeException(), isNull);
}

Future<void> _closeSheet(WidgetTester t) async {
  await t.tap(_inSheet(find.byTooltip('Close')));
  await t.pumpAndSettle();
  expect(find.byType(EduFlowFormSheet), findsNothing);
  expect(t.takeException(), isNull);
}

Future<void> _screen(WidgetTester t, Widget screen, bool dark) async {
  // Each route starts with its own state, as a fresh user visit.
  await t.pumpWidget(const SizedBox.shrink());
  await t.pumpAndSettle();
  await t.pumpWidget(_shell(screen, dark));
  await t.pumpAndSettle();
  expect(t.takeException(), isNull);
}

void main() {
  testWidgets(
      'directory action menu preserves endpoint, cancellation and gate filter semantics',
      (t) async {
    _size(t, 390);
    final requests = <http.Request>[];
    Future<void> choose(String tooltip, String item) async {
      await t.tap(find.byTooltip(tooltip));
      await t.pumpAndSettle();
      await t.tap(find.text(item).last);
      await t.pumpAndSettle();
    }

    await http.runWithClient(() async {
      await _screen(t, const ApiKeysScreen(), true);
      await choose('API key actions', 'Revoke');
      expect(find.text('Revoke this key?'), findsOneWidget);
      await t.tap(find.text('Cancel'));
      await t.pumpAndSettle();
      expect(requests.where((r) => r.method == 'DELETE'), isEmpty);
      await choose('API key actions', 'Revoke');
      await t.tap(find.widgetWithText(FilledButton, 'Revoke'));
      await t.pumpAndSettle();
      expect(
          requests.any((r) =>
              r.method == 'DELETE' && r.url.path.endsWith('/api-keys/1')),
          isTrue);
      await t.tap(find.text('Webhooks'));
      await t.pumpAndSettle();
      await choose('Webhook actions', 'Test webhook');
      await t.pumpAndSettle(const Duration(seconds: 4));
      expect(
          requests.any((r) =>
              r.method == 'POST' && r.url.path.endsWith('/webhooks/1/test')),
          isTrue);
      await _screen(t, const CampusGateScreen(), false);
      await choose('Filter by Status', 'Everyone today');
      expect(
          requests.any((r) =>
              r.url.path.endsWith('/campus/visitors') &&
              r.url.queryParameters['status'] != 'in'),
          isTrue);
      await choose('Visitor actions', 'Sign out');
      expect(
          requests.any((r) =>
              r.method == 'POST' &&
              r.url.path.endsWith('/campus/visitors/1/check-out')),
          isTrue);
      await _screen(t, const CampusOpsScreen(), false);
      await t.tap(find.text('PTM slots'));
      await t.pumpAndSettle();
      await choose('Slot actions', 'Confirm');
      expect(
          requests.any((r) =>
              r.method == 'PUT' &&
              r.url.path.endsWith('/campus/ptm/slots/1') &&
              (jsonDecode(r.body) as Map)['status'] == 'confirmed'),
          isTrue);
      expect(t.takeException(), isNull);
    },
        () => MockClient((r) async {
              requests.add(r);
              if (r.url.path.endsWith('/webhooks/1/test'))
                return _response({'ok': true});
              return _response(_fixture(r));
            }));
  });

  testWidgets(
      'profile save and CSV preview/import retain exact API payloads in bottom sheets',
      (t) async {
    _size(t, 320);
    // Unit-test isolates do not initialize a native file picker.
    FilePicker? previousPicker;
    try {
      previousPicker = FilePicker.platform;
    } catch (_) {}
    FilePicker.platform = _CsvPicker();
    addTearDown(() {
      if (previousPicker != null) FilePicker.platform = previousPicker;
    });
    final writes = <String, Map<String, dynamic>>{};
    await http.runWithClient(() async {
      await _screen(t, const ComplianceScreen(), true);
      await _openFab(t);
      await t.enterText(_inSheet(find.byType(TextField)).first, '56789');
      await t.tap(_inSheet(find.text('Save profile')));
      await t.pumpAndSettle();
      expect(writes['profile']?['udise_code'], '56789');
      expect(find.byType(EduFlowFormSheet), findsNothing);
      await _screen(t, const BoardImportScreen(), true);
      await t.tap(find.text('Choose a result sheet'));
      await t.pumpAndSettle();
      expect(find.byType(EduFlowFormSheet), findsOneWidget);
      await t.enterText(
          _inSheet(find.byType(TextField)).first, 'Mock Board Exam');
      final pickCsv = _inSheet(find.text('Choose CSV'));
      await t.ensureVisible(pickCsv);
      await t.pumpAndSettle();
      expect(pickCsv.hitTestable(), findsOneWidget);
      await t.tap(pickCsv);
      await t.pumpAndSettle();
      final previewButton = _inSheet(find.text('Preview'));
      await t.ensureVisible(previewButton);
      await t.pumpAndSettle();
      expect(previewButton.hitTestable(), findsOneWidget);
      await t.tap(previewButton);
      await t.pumpAndSettle();
      expect(writes['preview']?['exam_name'], 'Mock Board Exam');
      expect(writes['preview']?['csv'], contains('A27,Math,100,95'));
      final confirm = _inSheet(find.text('Import as a published exam'));
      await t.ensureVisible(confirm);
      await t.pumpAndSettle();
      await t.tap(confirm);
      await t.pumpAndSettle();
      expect(writes['import'], isNull);
      expect(find.text('Publish imported results?'), findsOneWidget);
      await t.tap(find.text('Publish results'));
      await t.pumpAndSettle();
      expect(writes['import'], writes['preview']);
      expect(t.takeException(), isNull);
      await _closeSheet(t);
    },
        () => MockClient((request) async {
              final path = request.url.path;
              if (request.method == 'PUT' &&
                  path.endsWith('/compliance/udise/profile')) {
                writes['profile'] =
                    jsonDecode(request.body) as Map<String, dynamic>;
                return _response(writes['profile']!);
              }
              if (request.method == 'POST' &&
                  path.endsWith('/board-results/preview')) {
                writes['preview'] =
                    jsonDecode(request.body) as Map<String, dynamic>;
                return _response({
                  'would_import': 1,
                  'students': 1,
                  'subjects': 1,
                  'lines_read': 1,
                  'problems': [],
                  'sample': []
                });
              }
              if (request.method == 'POST' &&
                  path.endsWith('/board-results/import')) {
                writes['import'] =
                    jsonDecode(request.body) as Map<String, dynamic>;
                return _response({'rows_imported': 1, 'students': 1});
              }
              return _response(_fixture(request));
            }));
  });

  for (final width in [320.0, 390.0, 1200.0]) {
    for (final dark in [false, true]) {
      testWidgets(
          'R22 directory search, counts, detail and status filter $width dark=$dark',
          (t) async {
        _size(t, width);
        final requests = <Uri>[];
        await http.runWithClient(() async {
          for (final entry in <(Widget, String)>[
            (const BellsScreen(), 'School hours'),
            (const CampusOpsScreen(), 'Example Student'),
            (const CampusGateScreen(), 'Example Visitor'),
            (const ProgrammesScreen(), 'Bachelor of Science'),
            (const SavedReportsScreen(), 'Attendance summary'),
            (const ApiKeysScreen(), 'Accounts import integration'),
          ]) {
            await _screen(t, entry.$1, dark);
            expect(find.textContaining(entry.$2), findsWidgets);
            await t.enterText(
                find.byType(TextField).first, 'NoSuchMatchingRecord123');
            await t.pumpAndSettle();
            expect(find.textContaining('No matching'), findsWidgets);
            expect(find.text('Records: 0'), findsOneWidget);
            await t.enterText(find.byType(TextField).first, '');
            await t.pumpAndSettle();
            expect(find.textContaining(entry.$2), findsWidgets);
            expect(find.text('Records: 1'), findsOneWidget);
            final row = find.byType(ModuleDirectoryRow);
            expect(row, findsOneWidget);
            final menu = find.descendant(
                of: row, matching: find.byType(PopupMenuButton<int>));
            expect(menu, findsOneWidget);
            final rowTitle = find.descendant(
                of: row, matching: find.textContaining(entry.$2));
            expect(rowTitle, findsOneWidget);
            expect(t.getCenter(menu).dx, greaterThan(t.getCenter(rowTitle).dx));
            // Opening a card reads the selected record rather than invoking a mutation.
            await t.tap(rowTitle);
            await t.pumpAndSettle();
            expect(find.text('Record details'), findsOneWidget);
            await t.pageBack();
            await t.pumpAndSettle();
            expect(t.takeException(), isNull);
          }
          await _screen(t, const CampusOpsScreen(), dark);
          await t.tap(find.byTooltip('Change filter'));
          await t.pumpAndSettle();
          await t.tap(find.text('Closed').last);
          await t.pumpAndSettle();
          expect(
              requests.any((r) =>
                  r.path.endsWith('/campus/incidents') &&
                  r.queryParameters['status'] == 'closed'),
              isTrue);
          await _screen(t, const ComplianceScreen(), dark);
          expect(find.byType(TextField), findsNothing);
          expect(find.text('12345'), findsOneWidget);
          await _openFab(t);
          expect(_inSheet(find.byType(TextField)), findsWidgets);
          await _closeSheet(t);
          expect(find.byType(TextField), findsNothing);
          expect(t.takeException(), isNull);
        },
            () => MockClient((request) async {
                  requests.add(request.url);
                  return _response(_fixture(request));
                }));
      });
    }
  }
  for (final width in [320.0, 390.0, 1200.0]) {
    testWidgets('secondary add/edit paths and report selection at $width',
        (t) async {
      _size(t, width);
      await http.runWithClient(() async {
        await _screen(t, const BellsScreen(), true);
        await t.tap(find.text('Rotations'));
        await t.pumpAndSettle();
        await _openFab(t);
        expect(find.text('Add a rotation'), findsOneWidget);
        await _closeSheet(t);
        await _screen(t, const ProgrammesScreen(), true);
        await t.tap(find.byTooltip('Programme actions'));
        await t.pumpAndSettle();
        await t.tap(find.text('Edit'));
        await t.pumpAndSettle();
        expect(find.byType(EduFlowFormSheet), findsOneWidget);
        expect(find.text('Edit programme'), findsOneWidget);
        await _closeSheet(t);
        await _screen(t, const SavedReportsScreen(), true);
        await t.tap(find.byTooltip('Report actions'));
        await t.pumpAndSettle();
        await t.tap(find.text('Edit'));
        await t.pumpAndSettle();
        expect(find.byType(EduFlowFormSheet), findsOneWidget);
        await _closeSheet(t);
        await _screen(t, const CampusOpsScreen(), true);
        await t.tap(find.text('PTM slots'));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        await _openFab(t);
        expect(find.text('Request a parent-teacher slot'), findsOneWidget);
        await _closeSheet(t);
        await t.ensureVisible(find.text('Surveys'));
        await t.pumpAndSettle();
        await t.tap(find.text('Surveys'));
        await t.pumpAndSettle();
        await _openFab(t);
        expect(_inSheet(find.text('New survey')), findsOneWidget);
        await _closeSheet(t);
        await _screen(t, const ComplianceScreen(), true);
        await _openFab(t);
        expect(find.text('Edit school profile'), findsOneWidget);
        await t.enterText(_inSheet(find.byType(TextField)).first, '99999');
        await _closeSheet(t);
        expect(find.text('12345'), findsOneWidget);
        await _screen(
            t, const ReportCardsScreen(selectFirstStudent: true), true);
        // The first student returned by the role-scoped list is now loaded.
        expect(find.textContaining('Example Student'), findsWidgets);
        expect(find.text('Example School'), findsOneWidget);
        expect(find.text('Mathematics'), findsOneWidget);
        expect(t.takeException(), isNull);
      }, () => MockClient((request) async => _response(_fixture(request))));
    });
  }

  for (final width in [320.0, 390.0, 1200.0]) {
    for (final dark in [false, true]) {
      testWidgets(
          'operations create sheets and responsive screens $width dark=$dark',
          (t) async {
        _size(t, width);
        await http.runWithClient(() async {
          for (final screen in <Widget>[
            const BellsScreen(),
            const ProgrammesScreen(),
            const SavedReportsScreen(),
            const ApiKeysScreen(),
            const PushScreen(),
            const CampusGateScreen(),
            const CampusOpsScreen(),
            const ComplianceScreen(),
            const BoardImportScreen(),
          ]) {
            await _screen(t, screen, dark);
            if (screen is BoardImportScreen) {
              await t.tap(find.text('Choose a result sheet'));
              await t.pumpAndSettle();
              expect(find.byType(EduFlowFormSheet), findsOneWidget);
            } else {
              await _openFab(t);
            }
            await _closeSheet(t);
          }
          await _screen(
              t, const ReportCardsScreen(selectFirstStudent: true), dark);
          expect(find.text('Example School'), findsOneWidget);
          await _screen(t, const MfaScreen(), dark);
          await t.tap(find.text('Set it up'));
          await t.pumpAndSettle();
          expect(find.byType(EduFlowFormSheet), findsOneWidget);
          expect(find.text('Turn it on'), findsOneWidget);
          await _closeSheet(t);
        }, () => MockClient((request) async => _response(_fixture(request))));
      });
    }

    testWidgets(
        'API key and MFA input routes preserve submit and cancel semantics $width',
        (t) async {
      _size(t, width);
      final submitted = <String, Map<String, dynamic>>{};
      bool enabled = false;
      await http.runWithClient(() async {
        await _screen(t, const ApiKeysScreen(), true);
        await _openFab(t);
        expect(
            t
                .widget<FilledButton>(
                    _inSheet(find.widgetWithText(FilledButton, 'Create key')))
                .onPressed,
            isNull);
        expect(submitted, isEmpty);
        await t.enterText(_inSheet(find.byType(TextFormField)), 'Finance test');
        await t.pumpAndSettle();
        await t.tap(_inSheet(find.text('Create key')));
        await t.pumpAndSettle();
        expect(submitted['/api-keys']?['name'], 'Finance test');
        expect(find.text('Copy this key now'), findsOneWidget);
        await t.tap(find.text('Copy and close'));
        await t.pumpAndSettle();
        expect(find.text('Copy this key now'), findsNothing);
        await t.tap(find.text('Webhooks'));
        await t.pumpAndSettle();
        await _openFab(t);
        await t.enterText(_inSheet(find.byType(TextFormField)),
            'https://example.invalid/hooks');
        await t.pumpAndSettle();
        await t.tap(_inSheet(find.text('Add webhook')));
        await t.pumpAndSettle();
        expect(submitted['/webhooks']?['url'], 'https://example.invalid/hooks');
        await _screen(t, const MfaScreen(), true);
        await t.tap(find.text('Set it up'));
        await t.pumpAndSettle();
        expect(find.byType(EduFlowFormSheet), findsOneWidget);
        await t.enterText(_inSheet(find.byType(TextFormField)), '123456');
        await t.tap(_inSheet(find.text('Turn it on')));
        await t.pumpAndSettle();
        expect(submitted['/mfa/enable']?['code'], '123456');
        expect(find.text('Save your recovery codes'), findsOneWidget);
        await t.tap(find.text('Copy and close'));
        await t.pumpAndSettle();
        expect(
            find.descendant(
                of: find.byType(EduFlowModuleCard),
                matching: find.text('Two-factor sign-in is on')),
            findsOneWidget);
        await t.tap(find.text('Turn it off'));
        await t.pumpAndSettle();
        expect(find.byType(EduFlowFormSheet), findsOneWidget);
        await _closeSheet(t);
        expect(submitted.containsKey('/mfa/disable'), false);
        expect(t.takeException(), isNull);
      },
          () => MockClient((request) async {
                if (request.method == 'POST') {
                  final suffix = [
                    'api-keys',
                    'webhooks',
                    'mfa/setup',
                    'mfa/enable',
                    'mfa/disable'
                  ].firstWhere((p) => request.url.path.endsWith('/' + p),
                      orElse: () => '');
                  if (suffix.isNotEmpty)
                    submitted['/' + suffix] =
                        jsonDecode(request.body) as Map<String, dynamic>;
                  if (suffix == 'mfa/enable') enabled = true;
                }
                return _response(_fixture(request, mfaEnabled: enabled));
              }));
    });
  }
}
