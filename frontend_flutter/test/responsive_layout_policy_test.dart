import 'package:eduflow_app/core/responsive_layout.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('navigation and picker breakpoints are shared and independent', () {
    for (final width in [320.0, 390.0, 599.0, 600.0, 768.0, 899.0]) {
      expect(EduFlowResponsive.usesDesktopRail(width), isFalse);
      expect(EduFlowResponsive.headerHeight(width), 64);
    }
    for (final width in [900.0, 1024.0, 1280.0, 1920.0, 2560.0]) {
      expect(EduFlowResponsive.usesDesktopRail(width), isTrue);
      expect(EduFlowResponsive.headerHeight(width), 56);
      expect(EduFlowResponsive.railWidth(width, collapsed: true), 64);
    }
    expect(EduFlowResponsive.usesCenteredModal(639), isFalse);
    expect(EduFlowResponsive.usesCenteredModal(640), isTrue);
    expect(EduFlowResponsive.desktopContentMaxWidth, 1600);
    expect(EduFlowResponsive.dialogRadius, 10);
  });

  test('actual container decides columns and width with no overflow', () {
    for (final available in [
      280.0,
      340.0,
      691.0,
      692.0,
      800.0,
      1044.0,
      1600.0
    ]) {
      final count = EduFlowResponsive.directoryColumns(available, 14);
      final width = EduFlowResponsive.directoryCardWidth(available, count);
      expect(width * count + (count - 1) * EduFlowResponsive.directoryGap,
          closeTo(available, .0001));
      if (count > 1) expect(width, greaterThanOrEqualTo(340));
      expect(EduFlowResponsive.directoryColumns(available, 19), 1);
    }
    expect(EduFlowResponsive.directoryColumns(691, 14), 1);
    expect(EduFlowResponsive.directoryColumns(692, 14), 2);
    expect(EduFlowResponsive.directoryColumns(1044, 14), 3);
    expect(EduFlowResponsive.directoryColumns(double.infinity, 14), 1);
    expect(EduFlowResponsive.fitsInline(550, 14, minimumWidth: 550), isTrue);
    expect(EduFlowResponsive.fitsInline(1600, 19, minimumWidth: 550), isFalse);
  });
}
