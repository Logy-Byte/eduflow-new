import 'package:flutter/material.dart';
import '../core/responsive_layout.dart';

/// Bounds a page body, not its app bar or navigation. Uses actual constraints
/// inside the workspace after the persistent rail, padding and safe areas.
class EduFlowContentWidth extends StatelessWidget {
  const EduFlowContentWidth({
    super.key,
    required this.child,
    this.maxWidth = EduFlowResponsive.recordMaxWidth,
  });

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: SizedBox(width: double.infinity, child: child),
    ),
  );
}
