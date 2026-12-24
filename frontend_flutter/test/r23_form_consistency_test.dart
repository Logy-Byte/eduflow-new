import 'package:eduflow_app/widgets/eduflow_search_select.dart';
import 'package:eduflow_app/widgets/student_form_controls.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final width in [320.0, 390.0]) {
    for (final dark in [false, true]) {
      testWidgets(
          'required labels, inline recovery and selection at $width dark=$dark',
          (t) async {
        t.view.physicalSize = Size(width, 800);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        final form = GlobalKey<FormState>();
        int? selected;
        var callbackCount = 0;
        await t.pumpWidget(MaterialApp(
          theme: dark
              ? ThemeData.dark(useMaterial3: true)
              : ThemeData.light(useMaterial3: true),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: dark),
            child: child!,
          ),
          home: Scaffold(
            body: StatefulBuilder(builder: (context, rebuild) {
              return Form(
                key: form,
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    TextFormField(
                      decoration: const InputDecoration(
                        label: StudentFormLabel('Name', required: true),
                      ),
                      autovalidateMode: AutovalidateMode.onUserInteraction,
                      validator: (v) =>
                          (v ?? '').trim().isEmpty ? 'Enter the name' : null,
                    ),
                    TextFormField(
                      decoration:
                          const InputDecoration(labelText: 'Optional note'),
                    ),
                    EduFlowSearchSelect<int>(
                      decoration: const InputDecoration(
                        label: StudentFormLabel('Student', required: true),
                      ),
                      items: const [
                        DropdownMenuItem(value: 1, child: Text('Asha')),
                        DropdownMenuItem(value: 2, child: Text('Arun')),
                      ],
                      value: selected,
                      validator: (v) => v == null ? 'Choose a student' : null,
                      onChanged: (v) => rebuild(() {
                        selected = v;
                        callbackCount++;
                      }),
                    ),
                  ],
                ),
              );
            }),
          ),
        ));
        for (final label in ['Name', 'Student']) {
          final marker = find.byWidgetPredicate(
              (w) => w is StudentFormLabel && w.text == label && w.required);
          expect(marker, findsOneWidget);
          final text = t.widget<Text>(
              find.descendant(of: marker, matching: find.byType(Text)));
          expect(text.semanticsLabel, '$label, required');
          final trailing =
              (text.textSpan as TextSpan).children!.last as TextSpan;
          expect(trailing.text, ' *');
          expect(trailing.style!.color,
              Theme.of(t.element(marker)).colorScheme.error);
        }
        expect(find.text('Optional note'), findsOneWidget);
        expect(find.text('Enter the name'), findsNothing);
        final requiredField = find.byType(TextFormField).first;
        await t.enterText(requiredField, 'temporary');
        await t.enterText(requiredField, '');
        await t.pumpAndSettle();
        expect(find.text('Enter the name'), findsOneWidget);
        expect(form.currentState!.validate(), isFalse);
        await t.pumpAndSettle();
        expect(find.text('Choose a student'), findsOneWidget);
        await t.enterText(requiredField, 'Verified name');
        await t.pumpAndSettle();
        expect(find.text('Enter the name'), findsNothing);
        await t.tap(find.byType(EduFlowSearchSelect<int>));
        await t.pumpAndSettle();
        expect(find.text('Student'), findsOneWidget);
        await t.tap(find.text('Asha'));
        await t.pumpAndSettle();
        expect(selected, 1);
        expect(callbackCount, 1);
        expect(find.text('Choose a student'), findsNothing);
        expect(form.currentState!.validate(), isTrue);
        expect(find.text('Verified name'), findsOneWidget);
        await t.tap(find.byType(EduFlowSearchSelect<int>));
        await t.pumpAndSettle();
        await t.tap(find.byTooltip('Cancel selection'));
        await t.pumpAndSettle();
        expect(selected, 1);
        expect(callbackCount, 1);
        expect(t.takeException(), isNull);
      });
    }
  }
}
