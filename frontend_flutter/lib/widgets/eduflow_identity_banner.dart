import 'package:flutter/material.dart';
import 'eduflow_ui_components.dart';

/// Reusable profile identity header. A restrained theme-colored cover and
/// real initials/portrait distinguish view mode from editable form fields.
class EduFlowIdentityBanner extends StatelessWidget {
  const EduFlowIdentityBanner(
      {super.key,
      required this.avatar,
      required this.role,
      this.title,
      required this.subtitle,
      this.status});
  final Widget avatar;
  final String role, subtitle;
  final String? title, status;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Stack(children: [
        Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: 80,
            child: CustomPaint(
                painter:
                    _IdentityArt(cs.primary, cs.primaryContainer, cs.surface))),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 34, 12, 12),
          child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
            Container(
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                  color: cs.surface,
                  shape: BoxShape.circle,
                  border: Border.all(color: cs.outlineVariant)),
              child: avatar,
            ),
            const SizedBox(width: 12),
            Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  if (title != null && title!.isNotEmpty) ...[
                    Text(title!,
                        style: Theme.of(context)
                            .textTheme
                            .titleMedium
                            ?.copyWith(fontWeight: FontWeight.w800)),
                    const SizedBox(height: 4),
                  ],
                  Text(subtitle,
                      style: Theme.of(context)
                          .textTheme
                          .titleSmall
                          ?.copyWith(fontWeight: FontWeight.w600)),
                  if (status != null && status!.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    EduFlowStatusBadge(label: status!),
                  ],
                ])),
          ]),
        ),
        PositionedDirectional(
            top: 7,
            end: 9,
            child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                    color: cs.surface.withValues(alpha: .94),
                    borderRadius: BorderRadius.circular(20)),
                child: Text(role,
                    style: Theme.of(context)
                        .textTheme
                        .labelSmall
                        ?.copyWith(fontWeight: FontWeight.w700)))),
      ]),
    );
  }
}

class _IdentityArt extends CustomPainter {
  final Color accent, container, surface;
  _IdentityArt(this.accent, this.container, this.surface);
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
        rect,
        Paint()
          ..shader = LinearGradient(
            colors: [container, surface],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ).createShader(rect));
    final brush = Paint()..color = accent.withValues(alpha: .10);
    final w = size.width, h = size.height;
    final wave = Path()
      ..moveTo(0, h)
      ..lineTo(0, h * .58)
      ..cubicTo(w * .30, h * .05, w * .41, h * .93, w * .73, h * .40)
      ..quadraticBezierTo(w * .88, h * .12, w, h * .2)
      ..lineTo(w, h)
      ..close();
    canvas.drawPath(wave, brush);
    canvas.drawCircle(Offset(w * .83, -h * .20), h * 1.1,
        Paint()..color = accent.withValues(alpha: .06));
  }

  @override
  bool shouldRepaint(covariant _IdentityArt old) =>
      old.accent != accent ||
      old.container != container ||
      old.surface != surface;
}
