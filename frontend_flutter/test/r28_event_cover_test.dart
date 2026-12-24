import 'package:eduflow_app/widgets/eduflow_event_cover.dart';
import 'package:eduflow_app/widgets/eduflow_identity_banner.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('cover only resolves explicit returned or synthetic image metadata', () {
    expect(EduFlowEventCover.resolve({}), isNull);
    expect(
        EduFlowEventCover.resolve({'image_url': 'file:///private/photo.png'}),
        isNull);
    expect(
        EduFlowEventCover.resolve(
            {'image_url': 'https://example.invalid/image.png'}),
        isA<NetworkImage>());
    expect(
        EduFlowEventCover.resolve({
          'preview_cover_asset': 'assets/illustrations/school-building.webp'
        }),
        isA<AssetImage>());
  });
  for (final width in [320.0, 1280.0]) {
    testWidgets('cover and identity header stay readable at $width', (t) async {
      await t.binding.setSurfaceSize(Size(width, 850));
      addTearDown(() => t.binding.setSurfaceSize(null));
      var opened = false;
      await t.pumpWidget(MaterialApp(
          home: Scaffold(
              body: Center(
                  child: SizedBox(
        width: width < 500 ? width - 24 : 420,
        child: ListView(shrinkWrap: true, children: [
          EduFlowEventCover(
              image:
                  const AssetImage('assets/illustrations/school-building.webp'),
              title: 'Campus exhibition',
              type: 'Cultural activity',
              date: '25 Dec 2026',
              color: Colors.blue,
              description: 'Sample exhibition',
              sampleCover: true,
              menu: IconButton(
                  onPressed: () {},
                  icon: const Icon(Icons.more_vert),
                  tooltip: 'Event actions'),
              onTap: () => opened = true),
          const SizedBox(height: 12),
          const EduFlowIdentityBanner(
              avatar: CircleAvatar(child: Text('AS')),
              role: 'Student',
              title: 'Sample Student',
              subtitle: 'Grade 1 A',
              status: 'ACTIVE'),
        ]),
      )))));
      await t.pumpAndSettle();
      expect(find.text('Campus exhibition'), findsOneWidget);
      expect(find.text('Sample cover'), findsOneWidget);
      expect(find.text('Cultural activity'), findsOneWidget);
      expect(find.byTooltip('Event actions'), findsOneWidget);
      await t.tap(find.text('Campus exhibition'));
      await t.pumpAndSettle();
      expect(opened, isTrue);
      expect(find.text('Sample Student'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }
}
