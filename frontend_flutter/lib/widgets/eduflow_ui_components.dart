import 'package:flutter/material.dart';
import '../core/constants.dart';

/// Gradient action pill button matching the Figma designs.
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
    final colors = gradientColors ??
        [
          const Color(0xFF6B51FF),
          const Color(0xFF4F39ED),
        ];

    Widget content = Container(
      height: height,
      padding: const EdgeInsets.symmetric(horizontal: 24),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: onPressed != null ? colors : [Colors.grey.shade400, Colors.grey.shade500],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(height / 2),
        boxShadow: onPressed != null
            ? [
                BoxShadow(
                  color: colors.last.withValues(alpha: 0.35),
                  blurRadius: 14,
                  offset: const Offset(0, 6),
                ),
              ]
            : null,
      ),
      child: Row(
        mainAxisSize: isFullWidth ? MainAxisSize.max : MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (icon != null) ...[
            Icon(icon, color: Colors.white, size: 18),
            const SizedBox(width: 8),
          ],
          Flexible(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w600,
                fontSize: 15,
              ),
            ),
          ),
        ],
      ),
    );

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(height / 2),
        child: isFullWidth ? SizedBox(width: double.infinity, child: content) : content,
      ),
    );
  }
}

/// Horizontal scrollable pill filter tabs (e.g. All, Class 1, Class 2 or All, Pending, Completed).
class EduFlowFilterTabs<T> extends StatelessWidget {
  final List<T> items;
  final T selectedItem;
  final String Function(T) labelBuilder;
  final ValueChanged<T> onSelected;

  const EduFlowFilterTabs({
    super.key,
    required this.items,
    required this.selectedItem,
    required this.labelBuilder,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      child: Row(
        children: items.map((item) {
          final isSelected = item == selectedItem;
          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: () => onSelected(item),
                borderRadius: BorderRadius.circular(20),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? (isDark
                            ? Theme.of(context).colorScheme.primary
                            : const Color(0xFF2E236C))
                        : (isDark
                            ? const Color(0xFF263349)
                            : const Color(0xFFF1F3F9)),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    labelBuilder(item),
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                      color: isSelected
                          ? Colors.white
                          : (isDark
                              ? const Color(0xFFCBD5E1)
                              : const Color(0xFF64748B)),
                    ),
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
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

  factory EduFlowStatusBadge.active({String label = 'Active', bool showArrow = true}) {
    return EduFlowStatusBadge(
      label: label,
      backgroundColor: const Color(0xFFE8F8F0),
      textColor: const Color(0xFF10B981),
      showArrow: showArrow,
    );
  }

  factory EduFlowStatusBadge.pending({String label = 'Pending', bool showArrow = true}) {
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
      backgroundColor: const Color(0xFFF0EDFF),
      textColor: const Color(0xFF6366F1),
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
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: backgroundColor ?? const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: textColor ?? const Color(0xFF475569),
            ),
          ),
          if (showArrow) ...[
            const SizedBox(width: 2),
            Icon(Icons.chevron_right, size: 12, color: textColor ?? const Color(0xFF475569)),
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
    this.borderRadius = 18,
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
          color: isDark ? AppConstants.darkBorder : const Color(0xFFF0EFF8),
        ),
        boxShadow: isDark
            ? null
            : [
                BoxShadow(
                  color: const Color(0xFF64748B).withValues(alpha: 0.06),
                  blurRadius: 14,
                  offset: const Offset(0, 4),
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
