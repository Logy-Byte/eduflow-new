import 'dart:ui';

import 'package:eduflow_app/state/auth_provider.dart';
import 'package:eduflow_app/widgets/app_shell.dart';
import 'package:eduflow_app/widgets/eduflow_icon.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _Owner extends AuthProvider {
  @override
  bool get isAuthenticated => true;
  @override
  bool hasPermission(String _) => true;
}

Future<void> _mount(WidgetTester t, double width, int route) async {
  t.view.physicalSize = Size(width, 900);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(ChangeNotifierProvider<AuthProvider>(
    create: (_) => _Owner(),
    child: MaterialApp(
        home: AppShell(
      selectedIndex: route,
      scaffoldKey: GlobalKey<ScaffoldState>(),
      onDestinationSelected: (_) {},
      onDrawerChanged: (_) {},
      child: const SizedBox.expand(),
    )),
  ));
  await t.pumpAndSettle();
}

void main() {
  for (final width in [390.0, 1280.0, 1920.0]) {
    testWidgets('header at $width keeps compact desktop and mobile touch sizes',
        (t) async {
      await _mount(t, width, 0);
      final header =
          t.widget<AppBar>(find.byKey(const ValueKey('home-sky-navbar')));
      final desktop = width >= 900;
      expect(header.toolbarHeight, desktop ? 56 : 64);
      final menu = find.ancestor(
        of: find.byIcon(Icons.menu_rounded),
        matching: find.byType(IconButton),
      );
      final notice = find.ancestor(
        of: find.byIcon(AppShell.destinations[10].icon),
        matching: find.byType(IconButton),
      );
      expect(t.getSize(notice), Size.square(desktop ? 40 : 48));
      if (desktop) {
        expect(menu, findsNothing);
        expect(header.leading, isNull);
        expect(header.leadingWidth, 0);
        expect(find.byTooltip('Collapse sidebar'), findsOneWidget);
      } else {
        expect(t.getSize(menu), const Size.square(48));
        expect(t.getCenter(menu).dy, closeTo(t.getCenter(notice).dy, .1));
      }
      final surround = t.widget<Material>(
          find.ancestor(of: notice, matching: find.byType(Material)).first);
      expect(surround.shape, isA<CircleBorder>());
      expect((surround.shape! as CircleBorder).side.width, greaterThan(0));
      expect(AppShell.destinations[10].icon,
          isNot(AppShell.destinations[35].icon));

      final search = find.ancestor(
        of: find.byIcon(Icons.search_rounded),
        matching: find.byType(AnimatedContainer),
      );
      expect(t.getSize(search), Size.square(desktop ? 40 : 48));
      final title =
          t.widget<Text>(find.byKey(const ValueKey('shell-page-title')));
      expect(title.style!.fontSize, desktop ? 20 : 18);
      expect(t.takeException(), isNull);
    });
  }

  for (final width in [900.0, 1920.0, 2560.0]) {
    testWidgets(
        'persistent rail and right-workspace header with bounded content at $width',
        (t) async {
      t.view.physicalSize = Size(width, 1080);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      var selected = 0;
      final scaffold = GlobalKey<ScaffoldState>();
      await t.pumpWidget(ChangeNotifierProvider<AuthProvider>(
        create: (_) => _Owner(),
        child: MaterialApp(
          home: StatefulBuilder(
              builder: (context, setState) => AppShell(
                    selectedIndex: selected,
                    scaffoldKey: scaffold,
                    onDestinationSelected: (index) =>
                        setState(() => selected = index),
                    onDrawerChanged: (_) {},
                    child: const SizedBox.expand(),
                  )),
        ),
      ));
      await t.pumpAndSettle();
      final student = find.byKey(const ValueKey('sidebar-destination-1'));
      final home = find.byKey(const ValueKey('sidebar-destination-0'));
      final measure = find.byKey(const ValueKey('desktop-content-measure'));
      final fullArea = find.byKey(const ValueKey('desktop-content'));
      expect(student.hitTestable(), findsOneWidget);
      expect(find.byTooltip('Collapse sidebar'), findsOneWidget);
      expect(t.getSize(find.byType(AppBar)).width,
          closeTo(width - (width >= 1280 ? 248 : 232), 1));
      expect(t.getSize(measure).width, lessThanOrEqualTo(1600));
      expect(t.getRect(measure).center.dx,
          closeTo(t.getRect(fullArea).center.dx, 1));
      final left = t.getRect(fullArea).left;
      await t.tap(student);
      await t.pumpAndSettle();
      expect(selected, 1);
      expect(student.hitTestable(), findsOneWidget);
      expect(t.getRect(fullArea).left, closeTo(left, 1));
      expect(t.getSize(find.byType(AppBar)).width,
          closeTo(width - (width >= 1280 ? 248 : 232), 1));
      await t.tap(home);
      await t.pumpAndSettle();
      expect(selected, 0);
      expect(find.byTooltip('Open navigation menu'), findsNothing);
      await t.tap(find.byTooltip('Collapse sidebar'));
      await t.pumpAndSettle();
      expect(find.byTooltip('Expand sidebar'), findsOneWidget);
      expect(find.byTooltip('Open navigation menu'), findsNothing);
      // Collapsed rail still selects a real destination; no hamburger needed.
      await t.tap(student);
      await t.pumpAndSettle();
      expect(selected, 1);
      expect(student.hitTestable(), findsOneWidget);
      expect(find.byTooltip('Open navigation menu'), findsNothing);
      expect(t.getRect(fullArea).left, closeTo(64, 1));
      expect(scaffold.currentState!.isDrawerOpen, isFalse);
      await t.tap(find.byTooltip('Expand sidebar'));
      await t.pumpAndSettle();
      expect(student.hitTestable(), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('desktop sidebar inactive labels remain crisp when hovered',
      (t) async {
    await _mount(t, 1280, 5);
    final student = find.byKey(const ValueKey('sidebar-destination-1'));
    await t.ensureVisible(student);
    await t.pumpAndSettle();
    final label = find.descendant(of: student, matching: find.text('Students'));
    final text = t.widget<Text>(label);
    final theme = Theme.of(t.element(label)).colorScheme;
    expect(text.style!.color, theme.onSurface);
    expect(text.style!.fontWeight, FontWeight.w500);
    expect(t.getSize(student).height, lessThan(48));
    final row =
        find.descendant(of: student, matching: find.byType(AnimatedContainer));
    final before = t.widget<AnimatedContainer>(row).decoration as BoxDecoration;
    expect(before.boxShadow, isEmpty);
    expect(before.borderRadius, BorderRadius.circular(24));
    final mouse = await t.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(t.getCenter(student));
    await t.pumpAndSettle();
    final hovered = t.widget<Text>(label);
    expect(hovered.style!.color, text.style!.color);
    expect(hovered.style!.fontWeight, text.style!.fontWeight);
    final after = t.widget<AnimatedContainer>(row).decoration as BoxDecoration;
    expect(after.color, isNot(before.color));
    expect(after.boxShadow, isEmpty);
    expect(after.borderRadius, before.borderRadius);
    final selected = find.byKey(const ValueKey('sidebar-destination-5'));
    final active = t
        .widget<AnimatedContainer>(find.descendant(
            of: selected, matching: find.byType(AnimatedContainer)))
        .decoration as BoxDecoration;
    expect(active.borderRadius, after.borderRadius);
    expect(t.takeException(), isNull);
  });

  testWidgets('desktop divider toggle stays circular on rail boundary',
      (t) async {
    await _mount(t, 1280, 1);
    final divider = find.byKey(const ValueKey('sidebar-divider-control'));
    final content = find.byKey(const ValueKey('desktop-content'));
    final collapse = find.byTooltip('Collapse sidebar');
    expect(collapse, findsOneWidget);
    expect(t.getSize(divider), const Size(40, 40));
    expect(t.getRect(divider).center.dx, closeTo(t.getRect(content).left, 1));
    await t.tap(collapse);
    await t.pumpAndSettle();
    expect(find.byTooltip('Expand sidebar'), findsOneWidget);
    expect(t.getRect(divider).center.dx, closeTo(t.getRect(content).left, 1));
    expect(t.getRect(divider).center.dx, closeTo(64, 1));
    await t.tap(find.byTooltip('Expand sidebar'));
    await t.pumpAndSettle();
    expect(find.byTooltip('Collapse sidebar'), findsOneWidget);
    expect(t.getRect(divider).center.dx, closeTo(248, 1));
    expect(t.takeException(), isNull);
  });

  testWidgets('desktop Home search grows to the left, keeping trailing anchor',
      (t) async {
    await _mount(t, 1280, 0);
    final anchor = find.byKey(const ValueKey('home-search-field'));
    final initial = t.getRect(anchor);
    await t.tap(find.byTooltip('Search pages'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 100));
    final intermediate = t.getRect(anchor);
    expect(intermediate.right, closeTo(initial.right, 1));
    expect(intermediate.width, greaterThan(initial.width));
    expect(intermediate.width, lessThan(420));
    await t.pumpAndSettle();
    final expanded = t.getRect(anchor);
    expect(expanded.right, closeTo(initial.right, 1));
    expect(expanded.width, greaterThan(intermediate.width));
    await t.tap(find.byTooltip('Collapse search'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 100));
    expect(t.getRect(anchor).right, closeTo(initial.right, 1));
    await t.pumpAndSettle();
    expect(t.getRect(anchor).width, closeTo(initial.width, 1));
    expect(t.takeException(), isNull);
  });

  testWidgets(
      'desktop workspace search popup is aligned and selectable at 1024 with scaled text',
      (t) async {
    t.view.physicalSize = const Size(1024, 768);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    int? selected;
    await t.pumpWidget(ChangeNotifierProvider<AuthProvider>(
      create: (_) => _Owner(),
      child: MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(1.3)),
          child: child!,
        ),
        home: AppShell(
          selectedIndex: 0,
          scaffoldKey: GlobalKey<ScaffoldState>(),
          onDestinationSelected: (index) => selected = index,
          onDrawerChanged: (_) {},
          child: const SizedBox.expand(),
        ),
      ),
    ));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Search pages'));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const ValueKey('home-search-input')),
        AppShell.destinations[34].title);
    await t.pumpAndSettle();
    final popup =
        t.getRect(find.byKey(const ValueKey('home-search-header-popup')));
    final field = t.getRect(find.byKey(const ValueKey('home-search-field')));
    final workspace = t.getRect(find.byKey(const ValueKey('desktop-content')));
    expect(popup.left, closeTo(field.left, 1));
    expect(popup.right, lessThanOrEqualTo(workspace.right - 7));
    final result = find.byKey(const ValueKey('home-search-result-34'));
    expect(result.hitTestable(), findsOneWidget);
    await t.tap(result);
    await t.pumpAndSettle();
    expect(selected, 34);
    expect(t.takeException(), isNull);
  });

  testWidgets(
      'retained Settings route highlights Settings, no duplicate sidebar rows',
      (t) async {
    await _mount(t, 1280, 34);
    expect(find.byKey(const ValueKey('sidebar-destination-34')), findsNothing);
    expect(find.byKey(const ValueKey('sidebar-destination-35')), findsNothing);
    final settings = find.byKey(const ValueKey('sidebar-destination-12'));
    expect(settings, findsOneWidget);
    expect(
        find.descendant(
            of: settings,
            matching: find.byWidgetPredicate(
                (w) => w is Semantics && w.properties.selected == true)),
        findsOneWidget);
    expect(find.text('Two-factor sign-in'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  for (final rtl in [false, true]) {
    testWidgets('back target stays an actual 48dp circle in AppBar rtl=$rtl',
        (t) async {
      var invoked = 0;
      await t.pumpWidget(MaterialApp(
        home: Directionality(
          textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
          child: Scaffold(
              appBar: AppBar(
            leading: EduFlowBackButton(onPressed: () => invoked++),
          )),
        ),
      ));
      final button = find.descendant(
        of: find.byType(EduFlowBackButton),
        matching: find.byType(IconButton),
      );
      expect(t.getSize(button), const Size(48, 48));
      final widget = t.widget<IconButton>(button);
      expect(widget.style!.shape!.resolve({}), isA<CircleBorder>());
      final material = t.widget<Material>(find
          .descendant(
              of: find.byType(EduFlowBackButton),
              matching: find.byType(Material))
          .first);
      expect(material.shape, isA<CircleBorder>());
      expect((material.shape! as CircleBorder).side.width, greaterThan(0));
      expect(find.byIcon(Icons.chevron_left_rounded), findsOneWidget);
      expect(Icons.chevron_left_rounded.matchTextDirection, isTrue);
      await t.tap(button);
      expect(invoked, 1);
      expect(t.takeException(), isNull);
    });
  }
}
