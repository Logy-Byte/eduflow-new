import 'package:eduflow_app/widgets/eduflow_icon.dart';
import 'package:flutter/material.dart';
import '../core/constants.dart';

/// Accessible, solid action button. Retains the existing button API.
class EduFlowPillButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final bool isFullWidth;
  final double height;
  final List<Color>? gradientColors;

  const EduFlowPillButton({
    super.key,
    required this.label,
    this.icon,
    this.onPressed,
    this.isFullWidth = false,
    this.height = 48,
    this.gradientColors,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final background = gradientColors != null && gradientColors!.isNotEmpty
        ? gradientColors!.first
        : scheme.primary;
    final foreground = gradientColors == null
        ? scheme.onPrimary
        : (ThemeData.estimateBrightnessForColor(background) == Brightness.dark
            ? Colors.white
            : const Color(0xFF152238));
    final button = FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: background,
        foregroundColor: foreground,
        minimumSize: Size(48, height < 48 ? 48 : height),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (icon != null) ...[
            EduFlowIcon(icon, size: 18),
            const SizedBox(width: 8),
          ],
          Flexible(child: Text(label, textAlign: TextAlign.center)),
        ],
      ),
    );
    return isFullWidth
        ? SizedBox(width: double.infinity, child: button)
        : button;
  }
}

/// Related views use a single secondary tab rail (not multiple outlined
/// action buttons). Flutter's TabBar supplies selection and focus semantics,
/// scroll-to-selected behavior and a continuous indicator transition.
class EduFlowFilterTabs<T> extends StatefulWidget {
  final List<T> items;
  final T selectedItem;
  final String Function(T) labelBuilder;
  final ValueChanged<T> onSelected;
  final IconData Function(T)? iconBuilder;

  const EduFlowFilterTabs({
    super.key,
    required this.items,
    required this.selectedItem,
    required this.labelBuilder,
    required this.onSelected,
    this.iconBuilder,
  });

  @override
  State<EduFlowFilterTabs<T>> createState() => _EduFlowFilterTabsState<T>();
}

class _EduFlowFilterTabsState<T> extends State<EduFlowFilterTabs<T>>
    with TickerProviderStateMixin {
  TabController? _controller;
  int get _selectedIndex {
    final index = widget.items.indexOf(widget.selectedItem);
    return index < 0 ? 0 : index;
  }

  void _syncController() {
    final duration = _controlDuration(context);
    if (_controller == null ||
        _controller!.length != widget.items.length ||
        _controller!.animationDuration != duration) {
      _controller?.dispose();
      _controller = TabController(
          length: widget.items.length,
          initialIndex: _selectedIndex,
          animationDuration: duration,
          vsync: this);
    } else if (_controller!.index != _selectedIndex) {
      _controller!.index = _selectedIndex;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncController();
  }

  @override
  void didUpdateWidget(covariant EduFlowFilterTabs<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncController();
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.items.isEmpty) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    final style = Theme.of(context).textTheme.labelLarge?.copyWith(
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ) ??
        const TextStyle(fontSize: 13, fontWeight: FontWeight.w600);
    return LayoutBuilder(builder: (context, bounds) {
      // Measure the real labels at the current text scale. Use equal widths
      // only when every label fits the actual parent, otherwise scroll.
      var widest = 48.0;
      var height = 48.0;
      final scaler = MediaQuery.textScalerOf(context);
      for (final item in widget.items) {
        final painter = TextPainter(
          text: TextSpan(text: widget.labelBuilder(item), style: style),
          textDirection: Directionality.of(context),
          textScaler: scaler,
          maxLines: 1,
        )..layout();
        final needed =
            painter.width + 28 + (widget.iconBuilder == null ? 0 : 26);
        if (needed > widest) widest = needed;
        if (painter.height + 20 > height) height = painter.height + 20;
        painter.dispose();
      }
      final scrollable = !bounds.hasBoundedWidth ||
          bounds.maxWidth > 560 ||
          widest * widget.items.length > bounds.maxWidth;
      return TabBar.secondary(
        controller: _controller,
        isScrollable: scrollable,
        tabAlignment: scrollable ? TabAlignment.start : TabAlignment.fill,
        indicatorSize: TabBarIndicatorSize.tab,
        indicator: UnderlineTabIndicator(
          borderSide: BorderSide(width: 3, color: scheme.primary),
          insets: const EdgeInsets.symmetric(horizontal: 10),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(3)),
        ),
        dividerColor: scheme.outlineVariant.withValues(alpha: .7),
        dividerHeight: 1,
        labelPadding: const EdgeInsets.symmetric(horizontal: 14),
        labelStyle: style,
        unselectedLabelStyle: style.copyWith(fontWeight: FontWeight.w500),
        labelColor: scheme.primary,
        unselectedLabelColor: scheme.onSurfaceVariant,
        splashBorderRadius: BorderRadius.circular(8),
        physics: const ClampingScrollPhysics(),
        onTap: (index) {
          widget.onSelected(widget.items[index]);
        },
        tabs: [
          for (final item in widget.items)
            Tab(
              height: height,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (widget.iconBuilder != null) ...[
                    EduFlowIcon(widget.iconBuilder!(item),
                        size: 18,
                        color: item == widget.selectedItem
                            ? scheme.primary
                            : scheme.onSurfaceVariant),
                    const SizedBox(width: 8),
                  ],
                  Text(widget.labelBuilder(item)),
                ],
              ),
            ),
        ],
      );
    });
  }
}

Duration _controlDuration(BuildContext context) =>
    MediaQuery.disableAnimationsOf(context) ||
            MediaQuery.accessibleNavigationOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 180);

/// A single motion policy for the directory filter popup.
AnimationStyle eduFlowFilterPopupAnimation(BuildContext context) =>
    _controlDuration(context) == Duration.zero
        ? AnimationStyle.noAnimation
        : const AnimationStyle(
            duration: Duration(milliseconds: 180),
            reverseDuration: Duration(milliseconds: 140),
            curve: Curves.easeOutCubic,
            reverseCurve: Curves.easeInCubic,
          );

ChipAnimationStyle _selectionMotion(BuildContext context) {
  final duration = _controlDuration(context);
  final style = AnimationStyle(duration: duration, reverseDuration: duration);
  return ChipAnimationStyle(
    enableAnimation: style,
    selectAnimation: style,
    avatarDrawerAnimation: style,
    deleteDrawerAnimation: style,
  );
}

/// A consistent single-selection chip for channels or attendance status.
/// Native ChoiceChip semantics, keyboard access, and disabled behavior remain
/// intact; the optional tint preserves a status color's meaning.
class EduFlowChoiceChip extends StatelessWidget {
  const EduFlowChoiceChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onSelected,
    this.icon,
    this.tint,
  });

  final String label;
  final bool selected;
  final ValueChanged<bool>? onSelected;
  final IconData? icon;
  final Color? tint;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = tint ?? scheme.primary;
    return ChoiceChip(
      label: Text(label),
      avatar: icon == null ? null : EduFlowIcon(icon!, size: 18, color: color),
      selected: selected,
      onSelected: onSelected,
      showCheckmark: true,
      checkmarkColor: scheme.onSurface,
      labelStyle: Theme.of(context)
          .textTheme
          .labelLarge
          ?.copyWith(fontWeight: selected ? FontWeight.w600 : FontWeight.w500),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      side: BorderSide(
        color: selected ? color.withValues(alpha: .50) : scheme.outlineVariant,
      ),
      selectedColor: color.withValues(alpha: .16),
      backgroundColor: scheme.surface,
      disabledColor: scheme.surfaceContainerLow,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      chipAnimationStyle: _selectionMotion(context),
    );
  }
}

/// The multi-selection cousin of the shared single-selection chip.
class EduFlowMultiChoiceChip extends StatelessWidget {
  const EduFlowMultiChoiceChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onSelected,
  });

  final String label;
  final bool selected;
  final ValueChanged<bool>? onSelected;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return FilterChip(
      label: Text(label),
      selected: selected,
      onSelected: onSelected,
      showCheckmark: true,
      checkmarkColor: scheme.onSurface,
      labelStyle: Theme.of(context)
          .textTheme
          .labelLarge
          ?.copyWith(fontWeight: selected ? FontWeight.w600 : FontWeight.w500),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      side: BorderSide(
        color: selected
            ? scheme.primary.withValues(alpha: .50)
            : scheme.outlineVariant,
      ),
      selectedColor: scheme.primary.withValues(alpha: .16),
      backgroundColor: scheme.surface,
      disabledColor: scheme.surfaceContainerLow,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      chipAnimationStyle: _selectionMotion(context),
    );
  }
}

/// Status Pill Badge (Active, Pending, Completed, Event, Exam, etc.)
class EduFlowStatusBadge extends StatelessWidget {
  final String label;
  final Color? textColor;
  final Color? backgroundColor;
  final bool showArrow;

  const EduFlowStatusBadge({
    super.key,
    required this.label,
    this.textColor,
    this.backgroundColor,
    this.showArrow = false,
  });

  factory EduFlowStatusBadge.active(
      {String label = 'Active', bool showArrow = true}) {
    return EduFlowStatusBadge(
      label: label,
      backgroundColor: const Color(0xFFE8F8F0),
      textColor: const Color(0xFF10B981),
      showArrow: showArrow,
    );
  }

  factory EduFlowStatusBadge.pending(
      {String label = 'Pending', bool showArrow = true}) {
    return EduFlowStatusBadge(
      label: label,
      backgroundColor: const Color(0xFFFFF7ED),
      textColor: const Color(0xFFF59E0B),
      showArrow: showArrow,
    );
  }

  factory EduFlowStatusBadge.completed({String label = 'Completed'}) {
    return EduFlowStatusBadge(
      label: label,
      backgroundColor: const Color(0xFFE8F8F0),
      textColor: const Color(0xFF10B981),
      showArrow: false,
    );
  }

  factory EduFlowStatusBadge.event({String label = 'Event'}) {
    return EduFlowStatusBadge(
      label: label,
      backgroundColor: const Color(0xFFE9F1FC),
      textColor: const Color(0xFF3976D2),
      showArrow: false,
    );
  }

  factory EduFlowStatusBadge.exam({String label = 'Exam'}) {
    return EduFlowStatusBadge(
      label: label,
      backgroundColor: const Color(0xFFE0F2FE),
      textColor: const Color(0xFF0284C7),
      showArrow: false,
    );
  }

  factory EduFlowStatusBadge.general({String label = 'General'}) {
    return EduFlowStatusBadge(
      label: label,
      backgroundColor: const Color(0xFFFEF3C7),
      textColor: const Color(0xFFD97706),
      showArrow: false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final base = textColor ?? scheme.onSurfaceVariant;
    final ink = dark
        ? Color.lerp(base, Colors.white, 0.42)!
        : (ThemeData.estimateBrightnessForColor(base) == Brightness.light
            ? Color.lerp(base, Colors.black, 0.36)!
            : base);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: dark
            ? Color.alphaBlend(base.withValues(alpha: 0.18), scheme.surface)
            : (backgroundColor ?? const Color(0xFFF1F5F9)),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(
              label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: ink,
              ),
            ),
          ),
          if (showArrow) ...[
            const SizedBox(width: 2),
            EduFlowIcon(Icons.chevron_right, size: 12, color: ink),
          ],
        ],
      ),
    );
  }
}

/// Standard EduFlow Card container with subtle shadow and border radius.
class EduFlowCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final Color? color;
  final VoidCallback? onTap;
  final double borderRadius;

  const EduFlowCard({
    super.key,
    required this.child,
    this.padding,
    this.color,
    this.onTap,
    this.borderRadius = 14,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = color ?? (isDark ? AppConstants.darkSurface : Colors.white);

    Widget content = Container(
      padding: padding ?? const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(borderRadius),
        border: Border.all(
          color: isDark ? AppConstants.darkBorder : const Color(0xFFE2E5E9),
        ),
        boxShadow: isDark
            ? null
            : [
                BoxShadow(
                  color: const Color(0xFF64748B).withValues(alpha: 0.06),
                  blurRadius: 10,
                  offset: const Offset(0, 2),
                ),
              ],
      ),
      child: child,
    );

    if (onTap != null) {
      return Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(borderRadius),
          child: content,
        ),
      );
    }
    return content;
  }
}

/// The approved Student filter visual, shared by all directory filters.
class EduFlowFilterFace extends StatelessWidget {
  const EduFlowFilterFace(
      {super.key,
      required this.label,
      this.icon = Icons.tune_rounded,
      this.enabled = true});
  final String label;
  final IconData icon;
  final bool enabled;
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
        constraints: const BoxConstraints(minHeight: 44, maxWidth: 360),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
            color: enabled ? cs.surface : cs.surfaceContainerLow,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: cs.outlineVariant)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          EduFlowIcon(icon,
              size: 18, color: enabled ? cs.primary : cs.onSurfaceVariant),
          const SizedBox(width: 6),
          Flexible(
              child: Text(label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: enabled ? cs.onSurface : cs.onSurfaceVariant,
                      ))),
          const SizedBox(width: 6),
          EduFlowIcon(Icons.expand_more_rounded,
              size: 18, color: cs.onSurfaceVariant),
        ]));
  }
}

class EduFlowFilterMenu<T> extends StatelessWidget {
  const EduFlowFilterMenu(
      {super.key,
      required this.items,
      required this.selectedItem,
      required this.labelBuilder,
      required this.onSelected,
      this.icon = Icons.tune_rounded,
      this.prefix,
      this.enabled = true});
  final List<T> items;
  final T selectedItem;
  final String Function(T) labelBuilder;
  final ValueChanged<T> onSelected;
  final IconData icon;
  final String? prefix;
  final bool enabled;
  @override
  Widget build(BuildContext context) {
    final active = enabled && items.isNotEmpty;
    final tooltip = prefix == null ? 'Change filter' : 'Filter by $prefix';
    final shape =
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(16));
    final face = EduFlowFilterFace(
      icon: icon,
      enabled: active,
      label: prefix == null
          ? labelBuilder(selectedItem)
          : '$prefix: ${labelBuilder(selectedItem)}',
    );
    // PopupMenuButton uses null to represent dismissal. For nullable domain
    // filters, encode the choice by index so "All" remains a real selection
    // and cancellation never changes the filtered list.
    if (items.any((item) => item == null)) {
      final selectedIndex = items.indexOf(selectedItem);
      return PopupMenuButton<int>(
        enabled: active,
        popUpAnimationStyle: eduFlowFilterPopupAnimation(context),
        tooltip: tooltip,
        initialValue: selectedIndex < 0 ? null : selectedIndex,
        shape: shape,
        itemBuilder: (_) => [
          for (var i = 0; i < items.length; i++)
            PopupMenuItem<int>(value: i, child: Text(labelBuilder(items[i])))
        ],
        onSelected: (i) {
          if (i >= 0 && i < items.length) onSelected(items[i]);
        },
        child: face,
      );
    }
    return PopupMenuButton<T>(
      enabled: active,
      popUpAnimationStyle: eduFlowFilterPopupAnimation(context),
      tooltip: tooltip,
      initialValue: selectedItem,
      shape: shape,
      itemBuilder: (_) => [
        for (final item in items)
          PopupMenuItem<T>(value: item, child: Text(labelBuilder(item)))
      ],
      onSelected: onSelected,
      child: face,
    );
  }
}

/// Common label for menu actions: identical icon size, spacing and text
/// wrapping for create/edit/delete actions across every module.
class EduFlowActionLabel extends StatelessWidget {
  const EduFlowActionLabel({
    super.key,
    required this.icon,
    required this.label,
    this.color,
  });

  final IconData icon;
  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          EduFlowIcon(icon, size: 18, color: color),
          const SizedBox(width: 10),
          Flexible(
              child: Text(label,
                  style: color == null ? null : TextStyle(color: color))),
        ],
      );
}
