import 'package:eduflow_app/core/responsive_layout.dart';
import 'package:eduflow_app/widgets/eduflow_icon.dart';
import 'dart:async';
import 'package:flutter/material.dart';

enum ToastType {
  info,
  success,
  warning,
  error,
}

/// Standardized top-center toast notification for EduFlow.
/// Appears smoothly below the AppBar on mobile, clear of the sidebar on desktop,
/// and never covers input fields or navigation controls.
class EduFlowToast {
  static OverlayEntry? _activeEntry;
  static Timer? _activeTimer;
  static _EduFlowToastWidgetState? _activeWidgetState;

  /// Display a toast notification at the top-center of the screen.
  static void show(
    BuildContext context,
    String message, {
    ToastType? type,
    Duration duration = const Duration(milliseconds: 3200),
  }) {
    if (!context.mounted || message.trim().isEmpty) return;

    // Infer type if omitted based on message content
    final resolvedType = type ?? _inferType(message);

    // Dismiss existing toast without delay
    dismiss(immediate: true);

    final overlay =
        Overlay.maybeOf(context, rootOverlay: true) ?? Overlay.of(context);

    final isDesktop =
        EduFlowResponsive.usesDesktopRail(MediaQuery.of(context).size.width);
    final padding = MediaQuery.of(context).padding;

    // Position: below AppBar on mobile (with gap), or top of main content canvas on desktop
    final topOffset = isDesktop
        ? (padding.top + 16.0)
        : (padding.top + kToolbarHeight + 12.0);

    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (ctx) {
        return Positioned(
          top: topOffset,
          left: isDesktop ? 260.0 : 16.0,
          right: isDesktop ? 0.0 : 16.0,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: _EduFlowToastWidget(
                message: message,
                type: resolvedType,
                onDismiss: () => dismiss(),
                onReady: (state) => _activeWidgetState = state,
                onRemoved: () {
                  // The overlay can be disposed with its enclosing navigator.
                  // Cancel the corresponding timer, without affecting a newer
                  // notification mounted in another overlay.
                  if (identical(_activeEntry, entry)) {
                    _activeTimer?.cancel();
                    _activeTimer = null;
                    _activeEntry = null;
                    _activeWidgetState = null;
                  }
                },
              ),
            ),
          ),
        );
      },
    );

    _activeEntry = entry;
    overlay.insert(entry);

    // Auto-dismiss after duration
    _activeTimer = Timer(duration, () {
      dismiss();
    });
  }

  static void showSuccess(BuildContext context, String message,
      {Duration? duration}) {
    show(context, message,
        type: ToastType.success,
        duration: duration ?? const Duration(milliseconds: 3000));
  }

  static void showError(BuildContext context, String message,
      {Duration? duration}) {
    show(context, message,
        type: ToastType.error,
        duration: duration ?? const Duration(milliseconds: 4000));
  }

  static void showWarning(BuildContext context, String message,
      {Duration? duration}) {
    show(context, message,
        type: ToastType.warning,
        duration: duration ?? const Duration(milliseconds: 3500));
  }

  static void showInfo(BuildContext context, String message,
      {Duration? duration}) {
    show(context, message,
        type: ToastType.info,
        duration: duration ?? const Duration(milliseconds: 3000));
  }

  /// Dismiss the currently active toast
  static void dismiss({bool immediate = false}) {
    _activeTimer?.cancel();
    _activeTimer = null;

    final entry = _activeEntry;
    final state = _activeWidgetState;
    if (entry == null) return;

    void removeEntry() {
      // An exit animation must never remove a newer toast.
      if (!identical(_activeEntry, entry)) return;
      _activeEntry = null;
      _activeWidgetState = null;
      try {
        entry.remove();
      } catch (_) {}
    }

    if (immediate || state == null) {
      removeEntry();
    } else {
      state.animateOut(removeEntry);
    }
  }

  /// Auto-infers the ToastType from message semantics if caller didn't specify
  static ToastType _inferType(String msg) {
    final lower = msg.toLowerCase();
    if (lower.contains('error') ||
        lower.contains('failed') ||
        lower.contains('fail') ||
        lower.contains('could not') ||
        lower.contains('cannot') ||
        lower.contains('invalid') ||
        lower.contains('exception') ||
        lower.contains('unable') ||
        lower.contains('enter your') ||
        lower.contains('must be') ||
        lower.contains('required')) {
      return ToastType.error;
    }
    if (lower.contains('success') ||
        lower.contains('saved') ||
        lower.contains('added') ||
        lower.contains('updated') ||
        lower.contains('created') ||
        lower.contains('submitted') ||
        lower.contains('issued') ||
        lower.contains('returned') ||
        lower.contains('recorded') ||
        lower.contains('completed')) {
      return ToastType.success;
    }
    if (lower.contains('warning') ||
        lower.contains('caution') ||
        lower.contains('select at least') ||
        lower.contains('pending') ||
        lower.contains('notice')) {
      return ToastType.warning;
    }
    return ToastType.info;
  }
}

/// Global convenience function
void showEduFlowToast(
  BuildContext context,
  String message, {
  ToastType? type,
  Duration duration = const Duration(milliseconds: 3200),
}) {
  EduFlowToast.show(context, message, type: type, duration: duration);
}

class _EduFlowToastWidget extends StatefulWidget {
  final String message;
  final ToastType type;
  final VoidCallback onDismiss;
  final ValueChanged<_EduFlowToastWidgetState> onReady;
  final VoidCallback onRemoved;

  const _EduFlowToastWidget({
    required this.message,
    required this.type,
    required this.onDismiss,
    required this.onReady,
    required this.onRemoved,
  });

  @override
  State<_EduFlowToastWidget> createState() => _EduFlowToastWidgetState();
}

class _EduFlowToastWidgetState extends State<_EduFlowToastWidget>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<Offset> _slideAnim;
  late final Animation<double> _fadeAnim;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 260),
      reverseDuration: const Duration(milliseconds: 180),
    );

    _slideAnim = Tween<Offset>(
      begin: const Offset(0, -0.4),
      end: Offset.zero,
    ).animate(CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    ));

    _fadeAnim = Tween<double>(begin: 0.0, end: 1.0).animate(CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOut,
      reverseCurve: Curves.easeIn,
    ));

    widget.onReady(this);
  }

  bool _started = false;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.accessibleNavigationOf(context)) {
      _controller.value = 1;
    } else {
      _controller.forward();
    }
  }

  void animateOut(VoidCallback onDone) {
    if (!mounted) {
      onDone();
      return;
    }
    if (MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.accessibleNavigationOf(context)) {
      onDone();
      return;
    }
    _controller.reverse().then((_) {
      onDone();
    });
  }

  @override
  void dispose() {
    widget.onRemoved();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    // Palette per ToastType
    Color bgColor;
    Color borderColor;
    Color textColor;
    Color iconColor;
    IconData iconData;

    switch (widget.type) {
      case ToastType.error:
        bgColor = isDark ? const Color(0xFF2D1619) : const Color(0xFFFEF2F2);
        borderColor =
            isDark ? const Color(0xFF7F1D1D) : const Color(0xFFFECACA);
        textColor = isDark ? const Color(0xFFFECDD3) : const Color(0xFF991B1B);
        iconColor = isDark ? const Color(0xFFF87171) : const Color(0xFFDC2626);
        iconData = Icons.error_outline_rounded;
        break;
      case ToastType.success:
        bgColor = isDark ? const Color(0xFF0F2B20) : const Color(0xFFECFDF5);
        borderColor =
            isDark ? const Color(0xFF065F46) : const Color(0xFFA7F3D0);
        textColor = isDark ? const Color(0xFFA7F3D0) : const Color(0xFF065F46);
        iconColor = isDark ? const Color(0xFF34D399) : const Color(0xFF059669);
        iconData = Icons.check_circle_outline_rounded;
        break;
      case ToastType.warning:
        bgColor = isDark ? const Color(0xFF2C200C) : const Color(0xFFFFFBEB);
        borderColor =
            isDark ? const Color(0xFF78350F) : const Color(0xFFFDE68A);
        textColor = isDark ? const Color(0xFFFDE68A) : const Color(0xFF92400E);
        iconColor = isDark ? const Color(0xFFFBBF24) : const Color(0xFFD97706);
        iconData = Icons.warning_amber_rounded;
        break;
      case ToastType.info:
        final scheme = Theme.of(context).colorScheme;
        bgColor = scheme.primaryContainer;
        borderColor = scheme.primary.withValues(alpha: .4);
        textColor = scheme.onPrimaryContainer;
        iconColor = scheme.onPrimaryContainer;
        iconData = Icons.info_outline_rounded;
        break;
    }

    return SlideTransition(
      position: _slideAnim,
      child: FadeTransition(
        opacity: _fadeAnim,
        child: Material(
          type: MaterialType.transparency,
          child: Stack(
            alignment: Alignment.centerLeft,
            children: [
              // A transient status message must not intercept a user's next
              // tap or scroll. Only the explicit dismiss target is interactive.
              IgnorePointer(
                child: Semantics(
                  liveRegion: true,
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(52, 11, 14, 11),
                    constraints: const BoxConstraints(minHeight: 48),
                    decoration: BoxDecoration(
                      color: bgColor,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: borderColor, width: 1.2),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black
                              .withValues(alpha: isDark ? 0.25 : 0.06),
                          blurRadius: 10,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        EduFlowIcon(iconData, color: iconColor, size: 20),
                        const SizedBox(width: 10),
                        Flexible(
                          child: Text(
                            widget.message,
                            style: Theme.of(context)
                                .textTheme
                                .bodyMedium
                                ?.copyWith(
                                  decoration: TextDecoration.none,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600,
                                  color: textColor,
                                  letterSpacing: -0.1,
                                  height: 1.3,
                                ),
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 2,
                top: 0,
                bottom: 0,
                child: Center(
                  child: Material(
                    type: MaterialType.transparency,
                    child: IconButton(
                      tooltip: 'Dismiss notification',
                      icon: EduFlowIcon(Icons.close_rounded,
                          size: 18, color: textColor),
                      onPressed: widget.onDismiss,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
