import 'package:eduflow_app/widgets/eduflow_field_glyph.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const expected = {
    'Active Institution Boundary': 'InstitutionScope',
    'DNS status': 'DnsStatus',
    'Tenant Host': 'HostGlobe',
    'Custom DNS': 'ServerStack01',
    'Plan & Status': 'PlanStatus',
    'Payment status': 'PaymentStatus',
    'State': 'RegionMap',
    'District': 'PinLocation01',
    'Location': 'Location01',
    'Address': 'Building01',
    'Boundary wall': 'BoundaryWall',
    'Drinking water': 'WaterDrop',
    'Ramp for wheelchair access': 'AccessibleFacility',
  };
  test('semantic fields do not collapse to duplicate info glyphs', () {
    for (final entry in expected.entries) {
      expect(EduFlowFieldGlyph.nameFor(entry.key), entry.value);
    }
    expect(expected.values.toSet().length, expected.length);
    expect(EduFlowFieldGlyph.nameFor('Parent host'), 'HostGlobe');
    expect(EduFlowFieldGlyph.nameFor('Plan status'), 'PlanStatus');
  });
  for (final dark in [false, true]) {
    testWidgets('semantic symbols paint in dark=$dark', (t) async {
      await t.pumpWidget(MaterialApp(
          theme: dark ? ThemeData.dark() : ThemeData.light(),
          home: Scaffold(
              body: Wrap(children: [
            for (final label in expected.keys)
              EduFlowFieldGlyph(label, size: 24),
          ]))));
      await t.pumpAndSettle();
      for (final name in expected.values) {
        final icon = find.byKey(ValueKey('eduflow-vector-$name'));
        expect(icon, findsOneWidget);
        expect(t.getSize(icon), const Size(24, 24));
      }
      expect(t.takeException(), isNull);
    });
  }
}
