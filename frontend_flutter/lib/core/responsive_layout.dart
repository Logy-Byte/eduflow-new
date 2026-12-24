/// One source of truth for window and component layout decisions.
///
/// Window width selects the navigation shell (MediaQuery). Component width
/// comes from its *actual* LayoutBuilder bounds after the rail, safe areas,
/// padding and scroll gutter are removed. Never infer a card's available width
/// from the physical screen width. All dimensions are Flutter logical pixels.
abstract final class EduFlowResponsive {
  static const double tabletBreakpoint = 600;
  static const double desktopBreakpoint = 900;
  static const double wideDesktopBreakpoint = 1280;
  static const double desktopContentMaxWidth = 1600;
  // One measure per content family. Dense directories and multi-panel
  // workspaces have room for columns; record details share a readable measure.
  // Settings and focused forms intentionally use a narrower reading measure.
  static const double directoryMaxWidth = 1240;
  static const double recordMaxWidth = 960;
  static const double focusedMaxWidth = 720;
  static const double desktopContentGutter = 20;
  static const double compactRailWidth = 64;
  static const double regularRailWidth = 232;
  static const double wideRailWidth = 248;

  static const double mobileHeaderHeight = 64;
  static const double desktopHeaderHeight = 56;
  static const double touchControlExtent = 48;
  static const double desktopControlExtent = 40;

  static const double centeredModalBreakpoint = 640;
  static const double dialogMaxWidth = 640;
  static const double dialogRadius = 10;
  static const double minimumDirectoryCardWidth = 340;
  static const double directoryGap = 12;
  static const double labeledToolbarBreakpoint = 620;
  static const double inlinePaginationBreakpoint = 550;
  static const double maximumRegularScaledLabel = 18;

  static bool usesDesktopRail(double windowWidth) =>
      windowWidth >= desktopBreakpoint;

  static bool usesCenteredModal(double windowWidth) =>
      windowWidth >= centeredModalBreakpoint;

  static double railWidth(double windowWidth, {required bool collapsed}) =>
      collapsed
          ? compactRailWidth
          : (windowWidth >= wideDesktopBreakpoint
              ? wideRailWidth
              : regularRailWidth);

  static double headerHeight(double windowWidth) =>
      usesDesktopRail(windowWidth) ? desktopHeaderHeight : mobileHeaderHeight;

  static double headerControlExtent(double windowWidth) =>
      usesDesktopRail(windowWidth) ? desktopControlExtent : touchControlExtent;

  static bool fitsInline(double componentWidth, double scaledLabelSize,
          {required double minimumWidth}) =>
      componentWidth.isFinite &&
      componentWidth >= minimumWidth &&
      scaledLabelSize <= maximumRegularScaledLabel;

  /// No arbitrary fixed card width: use minimum readable width, available
  /// container width and gap to choose a count, then distribute actual space.
  static int directoryColumns(double componentWidth, double scaledLabelSize,
      {double minimumCardWidth = minimumDirectoryCardWidth,
      int maxColumns = 4}) {
    if (!componentWidth.isFinite ||
        componentWidth <= 0 ||
        scaledLabelSize > maximumRegularScaledLabel) return 1;
    return ((componentWidth + directoryGap) / (minimumCardWidth + directoryGap))
        .floor()
        .clamp(1, maxColumns);
  }

  /// Sparse directories start at the first column. Once a full row exists,
  /// subsequent partial rows can balance around the content center.
  static bool centerDirectoryRow(int rowIndex) => rowIndex > 0;

  static double directoryCardWidth(double componentWidth, int columns) =>
      ((componentWidth - directoryGap * (columns - 1)) / columns)
          .clamp(0.0, double.infinity);
}
