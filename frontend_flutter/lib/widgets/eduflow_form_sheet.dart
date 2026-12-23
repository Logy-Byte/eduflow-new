import 'package:eduflow_app/widgets/eduflow_icon.dart';
import 'package:flutter/material.dart';
import 'eduflow_thin_scrollbar.dart';
import 'eduflow_keyboard_aware.dart';

/// Full-page form route; the same controls adapt instead of stacking sheets.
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

/// Shows an adaptive modern form modal.
/// On mobile (width < 640), displays as a flat, edge-to-edge modal bottom sheet.
/// On tablet / desktop (width >= 640), displays as a centered modern floating card.
Future<T?> showEduFlowModal<T>({
  required BuildContext context,
  required Widget Function(BuildContext) builder,
  bool isDismissible = true,
  bool enableDrag = true,
}) {
  final isMobile = MediaQuery.of(context).size.width < 640;
  if (isMobile) {
    return showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      isDismissible: isDismissible,
      enableDrag: enableDrag,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withOpacity(0.54),
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(ctx).viewInsets.bottom,
        ),
        child: EduFlowKeyboardAware(child: builder(ctx)),
      ),
    );
  } else {
    return showDialog<T>(
      context: context,
      barrierDismissible: isDismissible,
      barrierColor: Colors.black.withOpacity(0.54),
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        elevation: 0,
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: EduFlowKeyboardAware(child: builder(ctx)),
        ),
      ),
    );
  }
}

/// A modern, polished modal container for add, edit, and input screens.
/// Features a pill drag handle (on mobile), an accent-tinted icon badge,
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final fullPage = _EduFlowPageScope.of(context);
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    final isMobile = MediaQuery.of(context).size.width < 640;
    final primary = theme.colorScheme.primary;

    final badgeColor = iconColor ?? primary;
    final badgeBg = iconBgColor ??
        (isDark ? primary.withOpacity(0.18) : primary.withOpacity(0.09));

    final surfaceColor = theme.colorScheme.surface;
    final borderColor =
        isDark ? const Color(0xFF34404B) : const Color(0xFFE2E8F0);

    return Container(
      width: fullPage ? double.infinity : null,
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
            : BorderRadius.circular(24),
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
            // Top Drag Handle (Mobile only)
            if (isMobile && !fullPage && !keyboardOpen)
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
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  if (icon != null) ...[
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
                      child: EduFlowIcon(
                        icon,
                        color: badgeColor,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 14),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          title,
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.2,
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                        if (!keyboardOpen &&
                            subtitle != null &&
                            subtitle!.isNotEmpty) ...[
                          const SizedBox(height: 3),
                          Text(
                            subtitle!,
                            style: TextStyle(
                              fontSize: 13,
                              color:
                                  theme.colorScheme.onSurface.withOpacity(0.65),
                              height: 1.25,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    visualDensity: VisualDensity.standard,
                    icon: const EduFlowIcon(Icons.close_rounded, size: 20),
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
                  spacing: 4,
                  runSpacing: 8,
                  children: actions!,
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
