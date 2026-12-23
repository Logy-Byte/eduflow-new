import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:eduflow_app/screens/library_screen.dart';
import 'package:eduflow_app/state/auth_provider.dart';

class _Auth extends AuthProvider {
  @override
  bool hasPermission(String p) => true;
}

void main() {
  for (final width in [320.0, 390.0, 430.0, 1200.0]) {
    testWidgets('book menu is right aligned and opens edit action at $width',
        (t) async {
      t.view.physicalSize = Size(width, 780);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await http.runWithClient(() async {
        await t.pumpWidget(ChangeNotifierProvider<AuthProvider>(
            create: (_) => _Auth(),
            child: const MaterialApp(home: LibraryScreen())));
        await t.pumpAndSettle();
        final menu = find.byTooltip('Book actions');
        final title = find.text('Geometry');
        expect(title, findsOneWidget);
        expect(t.getRect(menu).left, greaterThan(t.getRect(title).left));
        expect(t.getRect(menu).right, lessThanOrEqualTo(width));
        await t.tap(menu);
        await t.pumpAndSettle();
        expect(find.text('Edit'), findsOneWidget);
        expect(find.text('Delete'), findsOneWidget);
        await t.tap(find.text('Edit'));
        await t.pumpAndSettle();
        expect(find.text('Edit book'), findsOneWidget);
        expect(t.takeException(), isNull);
      },
          () => MockClient((r) async => http.Response(
              jsonEncode(r.url.path.endsWith('/library/books')
                  ? [
                      {
                        'id': 2,
                        'title': 'Geometry',
                        'author': 'Example',
                        'isbn': '123',
                        'available_copies': 2,
                        'total_copies': 3
                      }
                    ]
                  : []),
              200,
              headers: {'content-type': 'application/json'})));
    });
  }
}
