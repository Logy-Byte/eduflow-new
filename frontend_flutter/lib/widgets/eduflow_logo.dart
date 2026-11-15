import 'package:flutter/material.dart';
import '../core/constants.dart';

/// The EduFlow mark: an open book whose pages flow into a wave, on a rounded accent square.
/// Drawn in code, so it needs no image file and follows the chosen accent color.
class EduFlowLogo extends StatelessWidget {
  final double size;
  final Color? color;
  const EduFlowLogo({super.key, this.size = 36, this.color});

  @override
  Widget build(BuildContext context) {
    final base = color ?? Theme.of(context).colorScheme.primary;
    return Semantics(
      label: 'EduFlow logo',
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [base, AppConstants.darken(base, 0.14)],
          ),
          borderRadius: BorderRadius.circular(size * 0.28),
        ),
        child: CustomPaint(painter: _MarkPainter()),
      ),
    );
  }
}

class _MarkPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final stroke = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.075
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    // Open book: two pages meeting at the spine.
    final book = Path()
      ..moveTo(w * 0.22, h * 0.34)
      ..quadraticBezierTo(w * 0.38, h * 0.28, w * 0.5, h * 0.38)
      ..quadraticBezierTo(w * 0.62, h * 0.28, w * 0.78, h * 0.34)
      ..lineTo(w * 0.78, h * 0.62)
      ..quadraticBezierTo(w * 0.62, h * 0.56, w * 0.5, h * 0.66)
      ..quadraticBezierTo(w * 0.38, h * 0.56, w * 0.22, h * 0.62)
      ..close();
    canvas.drawPath(book, stroke);
    canvas.drawLine(Offset(w * 0.5, h * 0.38), Offset(w * 0.5, h * 0.66), stroke);
    // The flow: a wave under the book.
    final wave = Path()
      ..moveTo(w * 0.26, h * 0.78)
      ..quadraticBezierTo(w * 0.38, h * 0.70, w * 0.5, h * 0.78)
      ..quadraticBezierTo(w * 0.62, h * 0.86, w * 0.74, h * 0.78);
    canvas.drawPath(wave, stroke..strokeWidth = w * 0.06);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
