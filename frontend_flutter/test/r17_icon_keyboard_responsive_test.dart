import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eduflow_app/widgets/eduflow_canvas_glyphs.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:eduflow_app/core/constants.dart';
import 'package:eduflow_app/state/auth_provider.dart';
import 'package:eduflow_app/screens/class_detail_screen.dart';
import 'package:eduflow_app/widgets/eduflow_icon.dart';
import 'package:eduflow_app/widgets/eduflow_paginator.dart';
import 'package:eduflow_app/widgets/student_form_controls.dart';
import 'package:eduflow_app/widgets/student_registration_wizard.dart';
import 'package:eduflow_app/widgets/faculty_form.dart';
import 'package:eduflow_app/widgets/room_forms.dart';
import 'package:eduflow_app/screens/classes_screen.dart';
import 'package:eduflow_app/widgets/academic_page.dart';
import 'package:eduflow_app/widgets/eduflow_scroll_fab.dart';

class _Auth extends AuthProvider {
  @override
  bool hasPermission(String p) => true;
}

void main() {
  testWidgets(
      'tight circular badge preserves 22px vector, transparent and centered',
      (t) async {
    await t.pumpWidget(const MaterialApp(
        home: Scaffold(
            body: Center(
                child: SizedBox.square(
                    dimension: 44,
                    child: EduFlowIcon(Icons.person_add_rounded, size: 22))))));
    await t.pumpAndSettle();
    final vector = find.byWidgetPredicate(
        (w) => w is CustomPaint && w.painter is EduFlowCanvasGlyphPainter);
    expect(t.getSize(vector), const Size(22, 22));
    final outer = t.getRect(find.byIcon(Icons.person_add_rounded));
    final actual = t.getRect(vector);
    expect(actual.center, outer.center);
    expect(find.byType(Image), findsNothing);
    expect(t.takeException(), isNull);
  });

  for (final dark in [false, true]) {
    testWidgets(
        'actual Add Student form transparent contact glyphs + keyboard at 320 dark=$dark',
        (t) async {
      t.view.physicalSize = const Size(320, 780);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(MaterialApp(
          theme: dark ? AppConstants.darkTheme : AppConstants.lightTheme,
          home: Scaffold(
              body: Builder(
                  builder: (c) => TextButton(
                      onPressed: () =>
                          showStudentRegistrationWizard(c, classes: []),
                      child: const Text('Open'))))));
      await t.tap(find.text('Open'));
      await t.pumpAndSettle();
      final expected = {
        'Student Full Name': 'Student',
        'Student Email': 'StudentEmail',
        'Contact Phone': 'StudentPhone',
        'Parent / Guardian Name': 'UserGroup',
        'Parent Email (for Parent Login)': 'ParentEmail',
        'Parent Phone (SMS/WhatsApp)': 'ParentPhone',
        'Parent Portal Password (optional)': 'ParentLock'
      };
      for (final entry in expected.entries) {
        final item = find.byWidgetPredicate(
            (w) => w is StudentFormField && w.label == entry.key);
        expect(item, findsOneWidget);
        final field =
            find.descendant(of: item, matching: find.byType(TextFormField));
        await t.ensureVisible(field);
        await t.pumpAndSettle();
        final glyph = find.descendant(
            of: item,
            matching: find.byWidgetPredicate(
                (w) => w is EduFlowGlyph && w.name == entry.value));
        expect(glyph, findsOneWidget);
        final vector = find.descendant(
            of: glyph,
            matching: find.byWidgetPredicate((w) =>
                w is CustomPaint && w.painter is EduFlowCanvasGlyphPainter));
        expect(t.getSize(vector), const Size(22, 22));
        expect(find.descendant(of: item, matching: find.byType(Image)),
            findsNothing);
      }
      final last = find.descendant(
          of: find.byWidgetPredicate((w) =>
              w is StudentFormField &&
              w.label == 'Parent Portal Password (optional)'),
          matching: find.byType(TextFormField));
      await t.ensureVisible(last);
      await t.tap(last);
      await t.pumpAndSettle();
      t.view.viewInsets = const FakeViewPadding(bottom: 370);
      await t.pump();
      await t.pump(const Duration(milliseconds: 250));
      await t.pumpAndSettle();
      expect(t.getRect(last).top, greaterThanOrEqualTo(0));
      expect(t.getRect(last).bottom, lessThanOrEqualTo(410));
      await t.enterText(last, '12345678');
      await t.pumpAndSettle();
      expect(t.widget<TextFormField>(last).controller!.text, '12345678');
      t.view.resetViewInsets();
      await t.pumpAndSettle();
      expect(t.widget<TextFormField>(last).controller!.text, '12345678');
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('faculty form uses distinct transparent faculty combinations',
      (t) async {
    t.view.physicalSize = const Size(320, 780);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
        home: Scaffold(
            body: Builder(
                builder: (c) => TextButton(
                    onPressed: () => showFacultyForm(c),
                    child: const Text('Open'))))));
    await t.tap(find.text('Open'));
    await t.pumpAndSettle();
    for (final name in [
      'Teaching',
      'FacultyEmail',
      'FacultyPhone',
      'FacultyLock'
    ]) {
      final glyph =
          find.byWidgetPredicate((w) => w is EduFlowGlyph && w.name == name);
      await t.ensureVisible(glyph);
      await t.pumpAndSettle();
      expect(
          t.getSize(find.descendant(
              of: glyph,
              matching: find.byWidgetPredicate((w) =>
                  w is CustomPaint && w.painter is EduFlowCanvasGlyphPainter))),
          const Size(22, 22));
    }
    expect(t.takeException(), isNull);
  });

  for (final resize in [false, true]) {
    testWidgets(
        'page jump field remains visible when keyboard opens resize=$resize',
        (t) async {
      t.view.physicalSize = const Size(320, 780);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      var page = 0;
      await t.pumpWidget(MaterialApp(
          home: Scaffold(
              body: StatefulBuilder(
                  builder: (c, set) => Column(children: [
                        const Spacer(),
                        EduFlowPaginator(
                            totalItems: 100,
                            page: page,
                            pageSize: 10,
                            onPageChanged: (p) => set(() => page = p),
                            onPageSizeChanged: (_) {})
                      ])))));
      await t.tap(find.byKey(const ValueKey('pagination-open-jump')));
      await t.pumpAndSettle();
      final input = find.byKey(const ValueKey('pagination-page-input'));
      await t.tap(input);
      if (resize) {
        t.view.physicalSize = const Size(320, 355);
      } else {
        t.view.viewInsets = const FakeViewPadding(bottom: 425);
      }
      await t.pump();
      await t.pump(const Duration(milliseconds: 250));
      await t.pumpAndSettle();
      expect(t.getRect(input).bottom, lessThanOrEqualTo(355));
      expect(t.getRect(input).top, greaterThanOrEqualTo(0));
      await t.enterText(input, '8');
      await t.pumpAndSettle();
      expect(t.widget<TextField>(input).controller!.text, '8');
      expect(t.getRect(input).bottom, lessThanOrEqualTo(355));
      await t.tap(find.text('Go'));
      await t.pumpAndSettle();
      t.view.physicalSize = const Size(320, 780);
      t.view.resetViewInsets();
      await t.pumpAndSettle();
      expect(page, 7);
      expect(find.text('71–80 of 100'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }

  for (final width in [320.0, 390.0, 1200.0]) {
    testWidgets('actual class detail timetable action bounds at $width',
        (t) async {
      t.view.physicalSize = Size(width, 800);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await http.runWithClient(() async {
        await t.pumpWidget(ChangeNotifierProvider<AuthProvider>(
            create: (_) => _Auth(),
            child: const MaterialApp(
                home: ClassDetailScreen(classId: 8, title: 'Grade 8 - A'))));
        await t.pumpAndSettle();
        await t.ensureVisible(find.text('Teachers & Subjects'));
        await t.pumpAndSettle();
        await t.tap(find.text('Teachers & Subjects'));
        await t.pumpAndSettle();
        final repeat = find.byKey(const ValueKey('class-repeat-day')),
            add = find.byKey(const ValueKey('class-add-period'));
        await t.ensureVisible(repeat);
        await t.ensureVisible(add);
        await t.pumpAndSettle();
        expect(t.getRect(repeat).right, lessThanOrEqualTo(width));
        expect(t.getRect(add).right, lessThanOrEqualTo(width));
        expect(t.getRect(add).left, greaterThanOrEqualTo(0));
        expect(t.getRect(add).width, greaterThan(48));
        expect(t.takeException(), isNull);
      },
          () => MockClient((r) async => http.Response(
              jsonEncode({
                'class_info': {'id': 8, 'name': 'Grade 8', 'section': 'A'},
                'teachers': [],
                'subjects': [
                  {
                    'name': 'Geography',
                    'code': 'DEMO',
                    'credits': 3,
                    'teacher_name': 'Neel Shah'
                  }
                ],
                'timetable': [
                  {
                    'id': 1,
                    'day_of_week': 4,
                    'period_number': 1,
                    'subject_name': 'Geography',
                    'teacher_name': 'Neel Shah',
                    'start_time': '09:00',
                    'end_time': '09:45'
                  }
                ]
              }),
              200,
              headers: {'content-type': 'application/json'})));
    });
  }
  testWidgets(
      'Rooms opens a full page, records are searchable, read-only has no add',
      (t) async {
    t.view.physicalSize = const Size(320, 780);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
        home: Scaffold(
            body: Builder(
                builder: (c) => TextButton(
                    child: const Text('Open rooms'),
                    onPressed: () => showRoomsPage(c,
                        rooms: [
                          {
                            'room_number': '101',
                            'building': 'East Wing',
                            'capacity': 40
                          },
                          {
                            'room_number': 'Physics Lab',
                            'building': 'Science Block',
                            'capacity': 24
                          }
                        ],
                        canManage: false,
                        onAdd: (_) async => null))))));
    await t.tap(find.text('Open rooms'));
    await t.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.byType(BottomSheet), findsNothing);
    expect(find.text('Rooms'), findsOneWidget);
    expect(find.text('Add room'), findsNothing);
    await t.enterText(find.byType(TextField), 'Physics');
    await t.pumpAndSettle();
    expect(find.text('Physics Lab'), findsOneWidget);
    expect(find.text('101'), findsNothing);
    expect(t.takeException(), isNull);
    await t.pageBack();
    await t.pumpAndSettle();
    expect(find.text('Open rooms'), findsOneWidget);
  });
  testWidgets(
      'Subjects paginator is after the final record and resets to next page top',
      (t) async {
    t.view.physicalSize = const Size(320, 780);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final subjects = List.generate(25,
        (i) => {'id': i + 1, 'name': 'Subject ${i + 1}', 'code': 'S${i + 1}'});
    await http.runWithClient(() async {
      await t.pumpWidget(ChangeNotifierProvider<AuthProvider>(
          create: (_) => _Auth(),
          child: const MaterialApp(home: ClassesScreen())));
      await t.pumpAndSettle();
      await t.tap(find.text('Subjects').first);
      await t.pumpAndSettle();
      expect(find.text('Subject 1'), findsOneWidget);
      expect(find.byType(EduFlowPaginator), findsNothing);
      final list = find.byKey(const ValueKey('subjects-page-0-20'));
      final scrollable =
          find.descendant(of: list, matching: find.byType(Scrollable));
      await t.scrollUntilVisible(find.byType(EduFlowPaginator), 250,
          scrollable: scrollable);
      await t.ensureVisible(find.byTooltip('Next page'));
      await t.pumpAndSettle();
      if (find.byTooltip('Next page').hitTestable().evaluate().isEmpty) {
        await t.scrollUntilVisible(find.byTooltip('Next page'), 120,
            scrollable: scrollable);
        await t.pumpAndSettle();
      }
      expect(find.byTooltip('Next page').hitTestable(), findsOneWidget);
      expect(t.getRect(find.byType(EduFlowPaginator)).top,
          greaterThanOrEqualTo(t.getRect(find.text('Subject 20')).bottom));
      await t.tap(find.byTooltip('Next page'));
      await t.pumpAndSettle();
      expect(find.text('Subject 21'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
        () => MockClient((r) async => http.Response(
            jsonEncode(r.url.path.endsWith('/subjects') ? subjects : []), 200,
            headers: {'content-type': 'application/json'})));
  });
  testWidgets(
      'password eye stays painted across rapid reversal and reduced-size control',
      (t) async {
    bool hidden = true;
    await t.pumpWidget(MaterialApp(
        home: Scaffold(
            body: StatefulBuilder(
                builder: (c, set) => StudentPasswordEye(
                    hidden: hidden,
                    enabled: true,
                    toggle: () => set(() => hidden = !hidden))))));
    final eye = find.byKey(const ValueKey('password-eye-vector'));
    expect(t.getSize(eye), const Size(22, 22));
    await t.tap(find.byTooltip('Show password'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 75));
    expect(eye, findsOneWidget);
    expect(t.getSize(eye), const Size(22, 22));
    await t.tap(find.byTooltip('Hide password'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 75));
    expect(eye, findsOneWidget);
    expect(t.getSize(eye), const Size(22, 22));
    await t.pumpAndSettle();
    expect(hidden, true);
    expect(t.takeException(), isNull);
  });

  testWidgets(
      'academic detail uses synchronous chevron, 12px action gap and field icon',
      (t) async {
    t.view.physicalSize = const Size(320, 780);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
        home: Scaffold(
            body: Builder(
                builder: (c) => TextButton(
                    child: const Text('Open'),
                    onPressed: () => Navigator.of(c).push(MaterialPageRoute(
                        builder: (_) =>
                            AcademicPage(title: 'Number patterns', children: [
                              const AcademicFact('Class', 'Grade 2 A'),
                              FilledButton(
                                  onPressed: () {},
                                  child: const Text('View submissions')),
                              OutlinedButton(
                                  onPressed: () {},
                                  child: const Text('My work / Submit work'))
                            ]))))))));
    await t.tap(find.text('Open'));
    await t.pumpAndSettle();
    final back = find.byType(EduFlowBackButton);
    expect(back, findsOneWidget);
    expect(find.byIcon(Icons.chevron_left_rounded), findsOneWidget);
    expect(find.byType(BackButton), findsNothing);
    final one =
        t.getRect(find.widgetWithText(FilledButton, 'View submissions'));
    final two =
        t.getRect(find.widgetWithText(OutlinedButton, 'My work / Submit work'));
    expect(two.top - one.bottom, greaterThanOrEqualTo(12));
    expect(find.byKey(const ValueKey('eduflow-vector-School')), findsOneWidget);
    await t.tap(back);
    await t.pumpAndSettle();
    expect(find.text('Open'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('last record action clears round FAB and FAB expands only at top',
      (t) async {
    t.view.physicalSize = const Size(320, 650);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    var deleted = false;
    final controller = ScrollController();
    await t.pumpWidget(MaterialApp(
        home: EduFlowScrollFabScope(
            child: Scaffold(
                floatingActionButton: EduFlowAdaptiveFab(
                    onPressed: () {},
                    icon: const EduFlowIcon(Icons.add),
                    label: const Text('Add student')),
                body: ListView.builder(
                    controller: controller,
                    padding: const EdgeInsets.only(bottom: 92),
                    itemCount: 30,
                    itemBuilder: (_, i) => ListTile(
                        title: Text('Row $i'),
                        trailing: IconButton(
                            tooltip: 'Delete $i',
                            icon:
                                const EduFlowIcon(Icons.delete_outline_rounded),
                            onPressed: () => deleted = true)))))));
    controller.jumpTo(controller.position.maxScrollExtent);
    await t.pumpAndSettle();
    final fab = find.byType(FloatingActionButton),
        delete = find.byTooltip('Delete 29');
    expect(t.widget<FloatingActionButton>(fab).isExtended, false);
    expect(t.getRect(delete).bottom, lessThan(t.getRect(fab).top));
    await t.tap(delete);
    await t.pumpAndSettle();
    expect(deleted, true);
    controller.jumpTo(0);
    await t.pumpAndSettle();
    expect(t.widget<FloatingActionButton>(fab).isExtended, true);
    expect(t.takeException(), isNull);
  });
}
