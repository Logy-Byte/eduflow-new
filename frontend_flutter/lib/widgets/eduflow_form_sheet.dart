import 'package:eduflow_app/core/responsive_layout.dart';
import 'package:eduflow_app/widgets/eduflow_icon.dart';
import 'package:flutter/material.dart';
import 'eduflow_thin_scrollbar.dart';
import 'eduflow_keyboard_aware.dart';

/// Full-page record/detail route. Use [showEduFlowForm] for create/edit.
Future<T?> showEduFlowPage<T>({
  required BuildContext context,
  required Widget Function(BuildContext) builder,
}) =>
    Navigator.of(context).push<T>(MaterialPageRoute<T>(
      builder: (ctx) => Scaffold(
          body: SafeArea(
              child: _EduFlowPageScope(
        child: EduFlowKeyboardAware(child: Builder(builder: builder)),
      ))),
    ));

class _EduFlowPageScope extends InheritedWidget {
  const _EduFlowPageScope({required super.child});
  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_EduFlowPageScope>() != null;
  @override
  bool updateShouldNotify(_EduFlowPageScope oldWidget) => false;
}

/// Opens a create or edit form as a protected bottom sheet. Since these forms
/// may contain a draft (or an in-flight request), scrim taps and drag-to-dismiss
/// must not bypass their own close/back handling. Successful saves still return
/// a result via Navigator.pop, exactly as they did from the old page route.
Future<T?> showEduFlowForm<T>({
  required BuildContext context,
  required Widget Function(BuildContext) builder,
}) =>
    showEduFlowModal<T>(
      context: context,
      builder: builder,
      isDismissible: false,
      enableDrag: false,
    );

class _EduFlowModalScope extends InheritedWidget {
  const _EduFlowModalScope({required this.enableDrag, required super.child});

  final bool enableDrag;

  static bool dragEnabledOf(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<_EduFlowModalScope>()
          ?.enableDrag ??
      true;

  @override
  bool updateShouldNotify(_EduFlowModalScope oldWidget) =>
      enableDrag != oldWidget.enableDrag;
}

/// Phones use the protected bottom sheet. Wider windows use a centered dialog
/// with the same content, keyboard support, result and dismissal contract.
const eduFlowDesktopDialogBreakpoint =
    EduFlowResponsive.centeredModalBreakpoint;
const eduFlowDesktopDialogMaxWidth = EduFlowResponsive.dialogMaxWidth;
const eduFlowDesktopDialogRadius = EduFlowResponsive.dialogRadius;

Future<T?> showEduFlowModal<T>({
  required BuildContext context,
  required Widget Function(BuildContext) builder,
  bool isDismissible = true,
  bool enableDrag = true,
  double desktopMaxWidth = eduFlowDesktopDialogMaxWidth,
}) {
  final media = MediaQuery.of(context);
  final reduce = media.disableAnimations || media.accessibleNavigation;
  // Clear the source field from the previous focus history; otherwise popping
  // the sheet can restore a search field and reopen the OS keyboard. Let the
  // new route establish its own focus scope for Tab / accessibility.
  final sourceFocus = FocusManager.instance.primaryFocus;
  final sourceContext = sourceFocus?.context;
  if (sourceContext != null &&
      (sourceContext.widget is EditableText ||
          sourceContext.findAncestorWidgetOfExactType<EditableText>() !=
              null)) {
    sourceFocus!.unfocus(disposition: UnfocusDisposition.scope);
  }
  if (EduFlowResponsive.usesCenteredModal(media.size.width)) {
    return showDialog<T>(
      context: context,
      barrierDismissible: isDismissible,
      barrierColor: Colors.black.withOpacity(0.54),
      // Keep the same navigator as the mobile sheet (rootNavigator defaults
      // differ between the Flutter APIs).
      useRootNavigator: false,
      animationStyle: reduce
          ? AnimationStyle.noAnimation
          : const AnimationStyle(
              duration: Duration(milliseconds: 280),
              reverseDuration: Duration(milliseconds: 200)),
      builder: (ctx) {
        final inset = MediaQuery.viewInsetsOf(ctx).bottom;
        return AnimatedPadding(
          duration: reduce ? Duration.zero : const Duration(milliseconds: 180),
          padding: EdgeInsets.only(bottom: inset),
          child: LayoutBuilder(
            builder: (context, bounds) {
              final horizontal = bounds.maxWidth < 680 ? 12.0 : 24.0;
              final vertical = inset > 0 || bounds.maxHeight < 480 ? 8.0 : 24.0;
              return Padding(
                padding: EdgeInsets.symmetric(
                    horizontal: horizontal, vertical: vertical),
                child: Align(
                  alignment: Alignment.center,
                  child: ConstrainedBox(
                    key: const ValueKey('eduflow-centered-modal'),
                    constraints: BoxConstraints(
                        maxWidth: desktopMaxWidth.clamp(
                            280.0, eduFlowDesktopDialogMaxWidth)),
                    child: Material(
                      type: MaterialType.transparency,
                      child: _EduFlowModalScope(
                        // The grab handle and drag dismissal belong to the
                        // mobile sheet, not the desktop dialog.
                        enableDrag: false,
                        child: EduFlowKeyboardAware(
                            child: Builder(builder: builder)),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    isDismissible: isDismissible,
    enableDrag: enableDrag,
    showDragHandle: false,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withOpacity(0.54),
    constraints:
        const BoxConstraints(maxWidth: EduFlowResponsive.dialogMaxWidth),
    sheetAnimationStyle: reduce
        ? AnimationStyle.noAnimation
        : const AnimationStyle(
            duration: Duration(milliseconds: 300),
            reverseDuration: Duration(milliseconds: 240),
          ),
    builder: (ctx) {
      final modalMedia = MediaQuery.of(ctx);
      final bottom = modalMedia.viewInsets.bottom > 0
          ? modalMedia.viewInsets.bottom
          : modalMedia.padding.bottom;
      return Padding(
        padding: EdgeInsets.only(bottom: bottom),
        child: _EduFlowModalScope(
          enableDrag: enableDrag,
          child: EduFlowKeyboardAware(child: Builder(builder: builder)),
        ),
      );
    },
  );
}

/// A modern, polished modal container for add, edit, and input screens.
/// Features an optional drag handle, an accent-tinted icon badge,
/// clean typography, scrollable body with keyboard padding, error banner,
/// and a pinned action footer.
class EduFlowFormSheet extends StatelessWidget {
  final String title;
  final String? subtitle;
  final IconData? icon;
  final Color? iconColor;
  final Color? iconBgColor;
  final String? error;
  final Widget body;
  final List<Widget>? actions;
  final VoidCallback? onClose;
  final double maxHeightFactor;

  const EduFlowFormSheet({
    super.key,
    required this.title,
    this.subtitle,
    this.icon,
    this.iconColor,
    this.iconBgColor,
    this.error,
    required this.body,
    this.actions,
    this.onClose,
    this.maxHeightFactor = 0.90,
  });

  // Explicitly named primary form actions get their corresponding glyph.
  // Preserve callback identity, key, original ButtonStyle and focus contract.
  // Leave existing icon buttons, custom children/loading states and unrelated
  // labels unchanged; these callers already control their own presentation.
  Widget _withActionIcon(Widget action) {
    // Keep original button semantics, focus and callback; add the same
    // deliberate cancel glyph to plain secondary actions without touching
    // custom or already icon-bearing buttons.
    if (action is TextButton &&
        action.child is Text &&
        (action.child! as Text).data?.trim().toLowerCase() == 'cancel') {
      final text = action.child! as Text;
      return TextButton(
        key: action.key,
        onPressed: action.onPressed,
        onLongPress: action.onLongPress,
        onHover: action.onHover,
        onFocusChange: action.onFocusChange,
        style: action.style,
        focusNode: action.focusNode,
        autofocus: action.autofocus,
        clipBehavior: action.clipBehavior,
        statesController: action.statesController,
        child: _actionLabel(Icons.close_rounded, text),
      );
    }
    if (action is OutlinedButton &&
        action.child is Text &&
        (action.child! as Text).data?.trim().toLowerCase() == 'cancel') {
      final text = action.child! as Text;
      return OutlinedButton(
        key: action.key,
        onPressed: action.onPressed,
        onLongPress: action.onLongPress,
        onHover: action.onHover,
        onFocusChange: action.onFocusChange,
        style: action.style,
        focusNode: action.focusNode,
        autofocus: action.autofocus,
        clipBehavior: action.clipBehavior,
        statesController: action.statesController,
        child: _actionLabel(Icons.close_rounded, text),
      );
    }
    if (action is! FilledButton || action.child is! Text) return action;
    final text = action.child! as Text;
    final label = text.data?.toLowerCase().trim() ?? '';
    final verb = label.split(RegExp(r'\s+')).first;
    final icon = switch (verb) {
      'save' || 'update' => Icons.save_outlined,
      'add' || 'create' => Icons.add_rounded,
      'delete' || 'remove' => Icons.delete_outline_rounded,
      'archive' => Icons.archive_outlined,
      'allocate' ||
      'assign' ||
      'approve' ||
      'confirm' =>
        Icons.check_circle_outline,
      'return' => Icons.assignment_return_outlined,
      'publish' => Icons.check_circle_rounded,
      'import' => Icons.upload_file_rounded,
      'record' => Icons.save_outlined,
      _ => null,
    };
    if (icon == null) return action;
    // The app's form actions use ordinary FilledButton, not the tonal
    // variant. Retain its exact padding/style by supplying a compact child
    // row rather than rebuilding with the icon constructor's extra padding.
    return FilledButton(
      key: action.key,
      onPressed: action.onPressed,
      onLongPress: action.onLongPress,
      onHover: action.onHover,
      onFocusChange: action.onFocusChange,
      style: action.style,
      focusNode: action.focusNode,
      autofocus: action.autofocus,
      clipBehavior: action.clipBehavior,
      statesController: action.statesController,
      child: _actionLabel(icon, text),
    );
  }

  Widget _actionLabel(IconData icon, Text text) =>
      Row(mainAxisSize: MainAxisSize.min, children: [
        EduFlowIcon(icon, size: 18),
        const SizedBox(width: 8),
        Flexible(child: text),
      ]);

  bool _plainCancel(Widget action) =>
      (action is TextButton &&
          action.child is Text &&
          (action.child! as Text).data?.trim().toLowerCase() == 'cancel') ||
      (action is OutlinedButton &&
          action.child is Text &&
          (action.child! as Text).data?.trim().toLowerCase() == 'cancel');

  List<Widget> _footerActions() {
    // Explicit SizedBox gaps date from Row footers; Wrap now owns the gap
    // between the actual controls. Dropping width-only placeholders avoids
    // blank trailing runs when the action group wraps on a phone.
    final items = actions!
        .where((item) => !(item is SizedBox &&
            item.child == null &&
            item.width != null &&
            item.width!.isFinite &&
            item.height == null))
        .toList();
    final firstPrimary = items.indexWhere((item) => item is FilledButton);
    if (firstPrimary >= 0) {
      final trailingCancels =
          items.skip(firstPrimary + 1).where(_plainCancel).toList();
      if (trailingCancels.isNotEmpty) {
        items.removeWhere(trailingCancels.contains);
        items.insertAll(firstPrimary, trailingCancels);
      }
    }
    return items.map(_withActionIcon).toList();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final fullPage = _EduFlowPageScope.of(context);
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    final isMobile =
        !EduFlowResponsive.usesCenteredModal(MediaQuery.sizeOf(context).width);
    final primary = theme.colorScheme.primary;

    final badgeColor = iconColor ?? primary;
    final badgeBg = iconBgColor ??
        (isDark ? primary.withOpacity(0.18) : primary.withOpacity(0.09));

    final surfaceColor = theme.colorScheme.surface;
    final borderColor =
        isDark ? const Color(0xFF34404B) : const Color(0xFFE2E8F0);

    return Container(
      width: double.infinity,
      height: fullPage ? double.infinity : null,
      key: const ValueKey('eduflow-form-surface'),
      constraints: BoxConstraints(
        maxHeight: fullPage
            ? double.infinity
            : MediaQuery.of(context).size.height * maxHeightFactor,
      ),
      decoration: BoxDecoration(
        color: surfaceColor,
        borderRadius: (isMobile || fullPage)
            ? BorderRadius.zero
            : BorderRadius.circular(eduFlowDesktopDialogRadius),
        border: (isMobile || fullPage)
            ? null
            : Border.all(color: borderColor, width: 1.2),
        boxShadow: (isMobile || fullPage)
            ? const []
            : [
                BoxShadow(
                  color: Colors.black.withOpacity(isDark ? 0.45 : 0.12),
                  blurRadius: 32,
                  offset: const Offset(0, 10),
                ),
              ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: Column(
          mainAxisSize: fullPage ? MainAxisSize.max : MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Optional drag handle. Guarded input forms deliberately omit it.
            if (!fullPage &&
                !keyboardOpen &&
                isMobile &&
                _EduFlowModalScope.dragEnabledOf(context))
              Center(
                child: Container(
                  margin: const EdgeInsets.only(top: 12, bottom: 4),
                  width: 42,
                  height: 4.5,
                  decoration: BoxDecoration(
                    color: isDark ? Colors.white24 : Colors.black12,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),

            // Header Section
            Padding(
              padding: EdgeInsets.fromLTRB(
                  20,
                  keyboardOpen
                      ? 4
                      : isMobile
                          ? 12
                          : 20,
                  16,
                  keyboardOpen ? 4 : 14),
              child: LayoutBuilder(builder: (context, bounds) {
                // The subtitle must not be squeezed into the narrow title
                // column between the icon and close target. At accessibility
                // text sizes it can consume nearly the entire sheet height.
                // Give it the real available width on compact containers.
                final largeText =
                    MediaQuery.textScalerOf(context).scale(18) > 23;
                final stackedSubtitle = bounds.maxWidth < 340 || largeText;
                // In a genuinely compact accessibility layout, prioritize
                // readable heading and close target over a decorative badge.
                final showBadge =
                    icon != null && !(bounds.maxWidth < 340 && largeText);
                final showSubtitle =
                    !keyboardOpen && subtitle != null && subtitle!.isNotEmpty;
                final subtitleWidget = Text(
                  subtitle ?? '',
                  style: TextStyle(
                    fontSize: 13,
                    color: theme.colorScheme.onSurface.withOpacity(0.65),
                    height: 1.25,
                  ),
                );
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        if (showBadge) ...[
                          Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: badgeBg,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: badgeColor.withOpacity(0.25),
                                width: 1,
                              ),
                            ),
                            child:
                                EduFlowIcon(icon, color: badgeColor, size: 22),
                          ),
                          const SizedBox(width: 12),
                        ],
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                title,
                                // Keep the complete semantic label; while an
                                // IME occupies the screen, cap the visual
                                // title so the actual input stays reachable.
                                maxLines: keyboardOpen ? 2 : null,
                                overflow:
                                    keyboardOpen ? TextOverflow.ellipsis : null,
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: -0.2,
                                  color: theme.colorScheme.onSurface,
                                ),
                              ),
                              if (showSubtitle && !stackedSubtitle) ...[
                                const SizedBox(height: 3),
                                subtitleWidget,
                              ],
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Close',
                          visualDensity: VisualDensity.standard,
                          icon:
                              const EduFlowIcon(Icons.close_rounded, size: 20),
                          style: IconButton.styleFrom(
                            foregroundColor:
                                theme.colorScheme.onSurface.withOpacity(0.7),
                            backgroundColor: isDark
                                ? Colors.white.withOpacity(0.06)
                                : Colors.black.withOpacity(0.04),
                            shape: const CircleBorder(),
                            minimumSize: const Size(48, 48),
                          ),
                          onPressed:
                              onClose ?? () => Navigator.of(context).maybePop(),
                        ),
                      ],
                    ),
                    if (showSubtitle && stackedSubtitle) ...[
                      const SizedBox(height: 8),
                      subtitleWidget,
                    ],
                  ],
                );
              }),
            ),

            Divider(
              height: 1,
              thickness: 1,
              color: isDark ? const Color(0xFF34404B) : const Color(0xFFF1F5F9),
            ),

            // Error Banner (if any)
            if (error != null && error!.isNotEmpty)
              Container(
                margin: const EdgeInsets.fromLTRB(20, 14, 20, 0),
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: theme.colorScheme.errorContainer.withOpacity(0.85),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: theme.colorScheme.error.withOpacity(0.3),
                    width: 1,
                  ),
                ),
                child: Row(
                  children: [
                    EduFlowIcon(
                      Icons.error_outline_rounded,
                      size: 20,
                      color: theme.colorScheme.error,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        error!,
                        style: TextStyle(
                          color: theme.colorScheme.onErrorContainer,
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

            // Scrollable Content
            Flexible(
              fit: fullPage ? FlexFit.tight : FlexFit.loose,
              child: EduFlowThinScrollbar(
                  builder: (context, controller) => SingleChildScrollView(
                        controller: controller,
                        primary: false,
                        physics: const BouncingScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
                        child: fullPage
                            ? Center(
                                child: ConstrainedBox(
                                    constraints:
                                        const BoxConstraints(maxWidth: 760),
                                    child: body))
                            : body,
                      )),
            ),

            // Footer Actions
            if (actions != null && actions!.isNotEmpty) ...[
              Divider(
                height: 1,
                thickness: 1,
                color:
                    isDark ? const Color(0xFF34404B) : const Color(0xFFF1F5F9),
              ),
              Container(
                width: double.infinity,
                padding: EdgeInsets.fromLTRB(
                    20, keyboardOpen ? 4 : 12, 20, keyboardOpen ? 4 : 16),
                color: isDark
                    ? const Color(0xFF111820).withOpacity(0.3)
                    : const Color(0xFFF8FAFC),
                child: Wrap(
                  alignment: WrapAlignment.end,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 8,
                  children: _footerActions(),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Shared full-page record directory. Data lists are not modal dialogs; actions
/// retain their existing return value and permission checks in the caller.
Future<T?> showEduFlowDataPage<T>(
        {required BuildContext context, required WidgetBuilder builder}) =>
    Navigator.of(context).push<T>(MaterialPageRoute(builder: builder));

class EduFlowDataPage extends StatelessWidget {
  const EduFlowDataPage(
      {super.key,
      required this.title,
      required this.body,
      this.actions = const []});
  final Widget title, body;
  final List<Widget> actions;
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: title, leading: EduFlowBackButton.maybe(context)),
        body: SafeArea(
            top: false,
            child: Center(
                child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 840),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                        child: Padding(
                            padding: const EdgeInsets.all(16), child: body)),
                    if (actions.isNotEmpty)
                      Padding(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                          child: Wrap(
                              alignment: WrapAlignment.end,
                              spacing: 10,
                              runSpacing: 8,
                              children: actions)),
                  ]),
            ))),
      );
}
