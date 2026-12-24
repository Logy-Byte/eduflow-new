import 'package:eduflow_app/core/responsive_layout.dart';
import 'eduflow_record_title.dart';
import 'dart:async';

import 'package:flutter/material.dart';

import 'app_shell.dart';
import 'eduflow_scroll_fab.dart';
import 'eduflow_icon.dart';
import 'eduflow_pull_refresh.dart';
import 'eduflow_ui_components.dart';
import 'eduflow_paginator.dart';

/// Position the FAB inside a centered content measure rather than flush to
/// an unrelated wide desktop edge. At mobile widths this is exactly endFloat.
class EduFlowBoundedFabLocation extends FloatingActionButtonLocation {
  const EduFlowBoundedFabLocation(this.maxContentWidth);
  final double maxContentWidth;

  @override
  Offset getOffset(ScaffoldPrelayoutGeometry geometry) {
    final normal = FloatingActionButtonLocation.endFloat.getOffset(geometry);
    final gutter = ((geometry.scaffoldSize.width - maxContentWidth) / 2)
        .clamp(0.0, double.infinity)
        .toDouble();
    return normal.translate(
        geometry.textDirection == TextDirection.rtl ? gutter : -gutter, 0);
  }
}

/// Shared frame for shell destinations. A pushed detail page keeps its own
/// back navigation; destinations use the shell title on phones.
class EduFlowModuleScaffold extends StatelessWidget {
  const EduFlowModuleScaffold({
    super.key,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.body,
    this.onReload,
    this.floatingActionButton,
    this.showMobileSubtitle = false,
    this.refreshEnabled = true,
    this.detailRoute = false,
    this.titleHeroTag,
    this.scrollBehindNavigation = false,
    this.maxContentWidth = EduFlowResponsive.directoryMaxWidth,
  });

  final String title, subtitle;
  final IconData icon;
  final Widget body;
  final FutureOr<void> Function()? onReload;
  final Widget? floatingActionButton;

  /// Only descriptive/non-directory screens should opt back into a visible
  /// second header on compact AppShell. Normally the shell title suffices and
  /// the directory search can be the very first body control.
  final bool showMobileSubtitle;

  /// Keeps the refresh owner mounted throughout a load but blocks additional
  /// gestures while a module is already fetching or editing.
  final bool refreshEnabled;
  final bool detailRoute;
  final Object? titleHeroTag;

  /// Limit overly long cards and form rows without fixing the viewport width.
  /// Compact layouts exhaust the actual available width. Focused pages such as
  /// board imports can opt into a narrower readable measure.
  final double maxContentWidth;

  /// When every scrolling viewport in a module consumes the shared tail,
  /// paint its content beneath the floating shell dock like Students.
  /// The safe clearance then belongs to the scroll extent, not a fixed strip.
  final bool scrollBehindNavigation;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final inset = AppShell.floatingBarInset(context);
    final windowWidth = MediaQuery.sizeOf(context).width;
    // On portrait tablets two-column directories can fit their complete
    // page while the floating action sits on top of the paginator. Reserve
    // its actual touch area in the scroll viewport, not an opaque bar.
    final tabletFabClearance = floatingActionButton != null &&
            inset > 0 &&
            windowWidth >= EduFlowResponsive.tabletBreakpoint &&
            !EduFlowResponsive.usesDesktopRail(windowWidth)
        ? 72.0
        : 0.0;
    final inShell = context.findAncestorWidgetOfExactType<AppShell>() != null;
    // The entire responsive shell now owns the root title at every width.
    final showHeader = !inShell && !detailRoute;
    final content = Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxContentWidth),
        child: Semantics(
          // Keep the module's explanatory text available to assistive technology
          // when a second visual banner would push its search off the top.
          label: showHeader ? null : subtitle,
          child: Padding(
            padding: EdgeInsets.only(
                bottom: tabletFabClearance > 0
                    ? inset + tabletFabClearance
                    : scrollBehindNavigation
                        ? 0
                        : inset),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Match the directory hierarchy: a quiet description and a
                // standard 48dp action, rather than a second banner card above
                // the real content. The phone shell already supplies the title.
                if (showHeader)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        if (!inShell) ...[
                          EduFlowIcon(icon,
                              color: theme.colorScheme.primary, size: 24),
                          const SizedBox(width: 10),
                        ],
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (!inShell) ...[
                                Text(title,
                                    style: theme.textTheme.titleLarge?.copyWith(
                                        fontWeight: FontWeight.w700)),
                                const SizedBox(height: 4),
                              ],
                              Text(subtitle,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                      color:
                                          theme.colorScheme.onSurfaceVariant)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                Expanded(
                  child: _ModuleScrollTailScope(
                    tail: tabletFabClearance > 0
                        ? 16
                        : (scrollBehindNavigation ? inset : 0) +
                            (floatingActionButton == null
                                ? (scrollBehindNavigation ? 16 : 0)
                                : 92),
                    child: body,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    return EduFlowScrollFabScope(
      identity: title,
      child: Scaffold(
        appBar: detailRoute
            ? AppBar(
                leading: EduFlowBackButton.maybe(context),
                title: EduFlowRecordTitle(
                    title: title,
                    tag: titleHeroTag,
                    style: theme.textTheme.titleLarge!
                        .copyWith(fontWeight: FontWeight.w700)))
            : null,
        floatingActionButton: floatingActionButton,
        floatingActionButtonLocation:
            EduFlowBoundedFabLocation(maxContentWidth),
        body: onReload == null
            ? content
            : EduFlowPullRefresh(
                onRefresh: onReload!, enabled: refreshEnabled, child: content),
      ),
    );
  }
}

/// Material preserves ripple and nested ListTile interactions.
class EduFlowModuleCard extends StatelessWidget {
  const EduFlowModuleCard({super.key, required this.child, this.margin});
  final Widget child;
  final EdgeInsetsGeometry? margin;
  @override
  Widget build(BuildContext context) => Padding(
        padding: margin ?? const EdgeInsets.symmetric(vertical: 4),
        child: EduFlowCard(
          padding: EdgeInsets.zero,
          child: Material(
            type: MaterialType.transparency,
            borderRadius: BorderRadius.circular(14),
            clipBehavior: Clip.antiAlias,
            child: child,
          ),
        ),
      );
}

/// Reserve room for the floating control in the scroll extent, not outside
/// the scrolling viewport. The rest of the list remains visible and draggable.
class _ModuleScrollTailScope extends InheritedWidget {
  const _ModuleScrollTailScope({required this.tail, required super.child});
  final double tail;
  static double of(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<_ModuleScrollTailScope>()
          ?.tail ??
      0;
  @override
  bool updateShouldNotify(_ModuleScrollTailScope oldWidget) =>
      tail != oldWidget.tail;
}

/// Native ListView with an end-of-content clearance only when the module has
/// a FAB. Preserve the actual list's key, physics and lazy item construction.
class EduFlowModuleListView extends StatelessWidget {
  const EduFlowModuleListView({
    Key? key,
    this.padding,
    required this.children,
    this.shrinkWrap = false,
    this.physics,
  })  : listKey = key,
        itemCount = null,
        itemBuilder = null,
        separatorBuilder = null,
        adaptiveDirectory = false,
        fullWidthTrailingItems = 0;
  const EduFlowModuleListView.separated({
    Key? key,
    this.padding,
    required this.itemCount,
    required this.itemBuilder,
    required this.separatorBuilder,
    this.shrinkWrap = false,
    this.physics,
    this.adaptiveDirectory = false,
    this.fullWidthTrailingItems = 0,
  })  : listKey = key,
        children = null;
  const EduFlowModuleListView.builder({
    Key? key,
    this.padding,
    required this.itemCount,
    required this.itemBuilder,
    this.shrinkWrap = false,
    this.physics,
  })  : listKey = key,
        children = null,
        separatorBuilder = null,
        adaptiveDirectory = false,
        fullWidthTrailingItems = 0;
  final Key? listKey;
  final EdgeInsetsGeometry? padding;
  final List<Widget>? children;
  final int? itemCount;
  final IndexedWidgetBuilder? itemBuilder, separatorBuilder;
  final bool shrinkWrap;
  final ScrollPhysics? physics;

  /// Opt in for homogeneous directory records, never for forms, tables or
  /// mixed sections. Each logical item and trailing full-width control retain
  /// their existing builder index, callback, route and pagination ownership.
  final bool adaptiveDirectory;
  final int fullWidthTrailingItems;

  @override
  Widget build(BuildContext context) {
    final tail = _ModuleScrollTailScope.of(context);
    final base =
        padding?.resolve(Directionality.of(context)) ?? EdgeInsets.zero;
    final effective =
        tail == 0 ? padding : base.copyWith(bottom: base.bottom + tail);
    if (children != null) {
      return ListView(
          key: listKey,
          padding: effective,
          shrinkWrap: shrinkWrap,
          physics: physics,
          children: children!);
    }
    if (separatorBuilder != null) {
      if (!adaptiveDirectory) {
        return ListView.separated(
            key: listKey,
            padding: effective,
            shrinkWrap: shrinkWrap,
            physics: physics,
            itemCount: itemCount!,
            itemBuilder: itemBuilder!,
            separatorBuilder: separatorBuilder!);
      }
      return LayoutBuilder(builder: (context, bounds) {
        const gap = EduFlowResponsive.directoryGap;
        // A tablet in either orientation may have less room than its window
        // width suggests (persistent rail). Use actual list constraints minus
        // padding and a small reserve for the desktop scrollbar.
        final usable = bounds.maxWidth.isFinite
            ? (bounds.maxWidth - base.horizontal - 8)
                .clamp(0.0, double.infinity)
            : 0.0;
        final columns = EduFlowResponsive.directoryColumns(
            usable, MediaQuery.textScalerOf(context).scale(14));
        final trailing = fullWidthTrailingItems.clamp(0, itemCount!);
        final records = itemCount! - trailing;
        final rows = (records + columns - 1) ~/ columns;
        return ListView.separated(
          key: listKey,
          padding: effective,
          shrinkWrap: shrinkWrap,
          physics: physics,
          itemCount: rows + trailing,
          separatorBuilder: separatorBuilder!,
          itemBuilder: (rowContext, index) {
            if (index >= rows) {
              return itemBuilder!(rowContext, records + index - rows);
            }
            final first = index * columns;
            if (columns == 1) return itemBuilder!(rowContext, first);
            final count = (records - first).clamp(0, columns);
            return LayoutBuilder(builder: (context, rowBounds) {
              final cardWidth = EduFlowResponsive.directoryCardWidth(
                  rowBounds.maxWidth, columns);
              // A sparse first row begins at the leading column. After a
              // complete row, balance any remaining partial row centrally.
              return Row(
                mainAxisAlignment: EduFlowResponsive.centerDirectoryRow(index)
                    ? MainAxisAlignment.center
                    : MainAxisAlignment.start,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var offset = 0; offset < count; offset++) ...[
                    if (offset > 0) const SizedBox(width: gap),
                    SizedBox(
                      width: cardWidth,
                      child: itemBuilder!(context, first + offset),
                    ),
                  ],
                ],
              );
            });
          },
        );
      });
    }
    return ListView.builder(
        key: listKey,
        padding: effective,
        shrinkWrap: shrinkWrap,
        physics: physics,
        itemCount: itemCount,
        itemBuilder: itemBuilder!);
  }
}

/// CustomScrollView equivalent: a final sliver, never a fixed opaque footer.
class EduFlowModuleScrollTail extends StatelessWidget {
  const EduFlowModuleScrollTail({super.key});
  @override
  Widget build(BuildContext context) => SliverToBoxAdapter(
      child: SizedBox(height: _ModuleScrollTailScope.of(context)));
}

/// Reusable Student-style local pagination for already loaded module records.
/// The paginator is the last scrolling row, so it clears the FAB and dock.
/// Query/month changes reset the page; refresh/mutation clamps it safely.
class EduFlowPagedModuleList extends StatefulWidget {
  const EduFlowPagedModuleList({
    super.key,
    required this.totalItems,
    required this.itemBuilder,
    required this.separatorBuilder,
    this.resetKey,
    this.header = const [],
  });

  final List<Widget> header;
  final int totalItems;
  final IndexedWidgetBuilder itemBuilder, separatorBuilder;
  final Object? resetKey;

  @override
  State<EduFlowPagedModuleList> createState() => _EduFlowPagedModuleListState();
}

class _EduFlowPagedModuleListState extends State<EduFlowPagedModuleList> {
  int _page = 0, _pageSize = 20;

  int get _lastPage =>
      widget.totalItems == 0 ? 0 : (widget.totalItems - 1) ~/ _pageSize;

  @override
  void didUpdateWidget(covariant EduFlowPagedModuleList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.resetKey != widget.resetKey) _page = 0;
    _page = _page.clamp(0, _lastPage);
  }

  @override
  Widget build(BuildContext context) {
    final page = _page.clamp(0, _lastPage);
    final start = page * _pageSize;
    final count = (widget.totalItems - start).clamp(0, _pageSize);
    final showPaginator = widget.totalItems > 10;
    return LayoutBuilder(builder: (context, bounds) {
      // Compact directory cards can share a row only when each retains a
      // readable width. Keep full-width headers and the paginator separate.
      final columns = EduFlowResponsive.directoryColumns(
          bounds.maxWidth, MediaQuery.textScalerOf(context).scale(14));
      final rowCount = (count + columns - 1) ~/ columns;
      return EduFlowModuleListView.separated(
        padding: EdgeInsets.zero,
        key: ValueKey((widget.resetKey, page, _pageSize)),
        itemCount: widget.header.length + rowCount + (showPaginator ? 1 : 0),
        separatorBuilder: widget.separatorBuilder,
        itemBuilder: (context, index) {
          if (index < widget.header.length) return widget.header[index];
          final rowIndex = index - widget.header.length;
          if (rowIndex == rowCount) {
            return EduFlowPaginator(
              totalItems: widget.totalItems,
              page: page,
              pageSize: _pageSize,
              onPageChanged: (value) => setState(() => _page = value),
              onPageSizeChanged: (value) => setState(() {
                _pageSize = value;
                _page = 0;
              }),
            );
          }
          final first = start + rowIndex * columns;
          if (columns == 1) return widget.itemBuilder(context, first);
          return _balancedDirectoryRow(
            rowIndex: rowIndex,
            columns: columns,
            count: (start + count - first).clamp(0, columns),
            childAt: (offset) => widget.itemBuilder(context, first + offset),
          );
        },
      );
    });
  }
}

/// A bounded detail section inside an existing vertical scroll surface.
/// Avoid nesting an independent scrollable; each record group owns its page.
class EduFlowPagedSection extends StatefulWidget {
  const EduFlowPagedSection({
    super.key,
    required this.totalItems,
    required this.itemBuilder,
    this.resetKey,
  });
  final int totalItems;
  final IndexedWidgetBuilder itemBuilder;
  final Object? resetKey;

  @override
  State<EduFlowPagedSection> createState() => _EduFlowPagedSectionState();
}

class _EduFlowPagedSectionState extends State<EduFlowPagedSection> {
  int _page = 0, _pageSize = 20;
  int get _lastPage =>
      widget.totalItems == 0 ? 0 : (widget.totalItems - 1) ~/ _pageSize;

  @override
  void didUpdateWidget(covariant EduFlowPagedSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.resetKey != widget.resetKey) _page = 0;
    _page = _page.clamp(0, _lastPage);
  }

  void _revealSection() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted)
        Scrollable.ensureVisible(context,
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 180),
            alignment: 0,
            curve: Curves.easeOut);
    });
  }

  @override
  Widget build(BuildContext context) {
    final page = _page.clamp(0, _lastPage);
    final start = page * _pageSize;
    final end = (start + _pageSize).clamp(0, widget.totalItems);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = start; i < end; i++) widget.itemBuilder(context, i),
        if (widget.totalItems > 10)
          EduFlowPaginator(
            totalItems: widget.totalItems,
            page: page,
            pageSize: _pageSize,
            scrollToStart: false,
            onPageChanged: (value) {
              setState(() => _page = value);
              _revealSection();
            },
            onPageSizeChanged: (value) {
              setState(() {
                _pageSize = value;
                _page = 0;
              });
              _revealSection();
            },
          ),
      ],
    );
  }
}

/// An already-paginated directory can reflow without changing how its screen
/// owns the page, search, controller, record identity, or query.
class EduFlowAdaptiveDirectoryList extends StatelessWidget {
  const EduFlowAdaptiveDirectoryList({
    super.key,
    required this.itemCount,
    required this.itemBuilder,
    this.header = const [],
    this.footer,
    this.controller,
    this.padding = EdgeInsets.zero,
    this.gap = 8,
  });

  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  final List<Widget> header;
  final Widget? footer;
  final ScrollController? controller;
  final EdgeInsetsGeometry padding;
  final double gap;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, bounds) {
          final usable = bounds.maxWidth -
              padding.resolve(Directionality.of(context)).horizontal;
          final columns = EduFlowResponsive.directoryColumns(
              usable, MediaQuery.textScalerOf(context).scale(14));
          final rows = (itemCount + columns - 1) ~/ columns;
          return ListView.separated(
            controller: controller,
            physics: const AlwaysScrollableScrollPhysics(),
            padding: padding,
            itemCount: header.length + rows + (footer == null ? 0 : 1),
            separatorBuilder: (_, __) => SizedBox(height: gap),
            itemBuilder: (context, index) {
              if (index < header.length) return header[index];
              final row = index - header.length;
              if (row == rows) return footer!;
              final first = row * columns;
              if (columns == 1) return itemBuilder(context, first);
              return _balancedDirectoryRow(
                rowIndex: row,
                columns: columns,
                count: (itemCount - first).clamp(0, columns),
                childAt: (offset) => itemBuilder(context, first + offset),
              );
            },
          );
        },
      );
}

Widget _balancedDirectoryRow({
  required int rowIndex,
  required int columns,
  required int count,
  required Widget Function(int) childAt,
}) =>
    LayoutBuilder(builder: (context, rowBounds) {
      const gap = EduFlowResponsive.directoryGap;
      final cardWidth =
          EduFlowResponsive.directoryCardWidth(rowBounds.maxWidth, columns);
      return Row(
        mainAxisAlignment: EduFlowResponsive.centerDirectoryRow(rowIndex)
            ? MainAxisAlignment.center
            : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var offset = 0; offset < count; offset++) ...[
            if (offset > 0) const SizedBox(width: gap),
            SizedBox(width: cardWidth, child: childAt(offset)),
          ],
        ],
      );
    });
