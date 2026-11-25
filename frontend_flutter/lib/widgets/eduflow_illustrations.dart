import 'dart:math' as math;
import 'package:flutter/material.dart';

/// 3D-styled School Building Illustration rendered via CustomPainter.
class SchoolBuildingIllustration extends StatelessWidget {
  final double size;
  const SchoolBuildingIllustration({super.key, this.size = 140});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size * 0.9,
      child: CustomPaint(
        painter: _SchoolBuildingPainter(),
      ),
    );
  }
}

class _SchoolBuildingPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // Soft ground shadow
    final shadowPaint = Paint()
      ..color = const Color(0x221E1B4B)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8);
    canvas.drawOval(
      Rect.fromCenter(center: Offset(w * 0.5, h * 0.88), width: w * 0.88, height: h * 0.16),
      shadowPaint,
    );

    // Green bushes / trees at base
    final bushPaint1 = Paint()..color = const Color(0xFF48BB78);
    final bushPaint2 = Paint()..color = const Color(0xFF38A169);
    canvas.drawCircle(Offset(w * 0.14, h * 0.82), w * 0.08, bushPaint2);
    canvas.drawCircle(Offset(w * 0.22, h * 0.84), w * 0.07, bushPaint1);
    canvas.drawCircle(Offset(w * 0.78, h * 0.84), w * 0.07, bushPaint1);
    canvas.drawCircle(Offset(w * 0.86, h * 0.82), w * 0.08, bushPaint2);

    // Main school building wall base (Left & Right Wings)
    final wallBasePaint = Paint()..color = const Color(0xFFF3E8FF); // light lilac/brick
    final wallShadowPaint = Paint()..color = const Color(0xFFD8B4FE);
    final wallRoofPaint = Paint()..color = const Color(0xFF6B46C1);
    final roofAccentPaint = Paint()..color = const Color(0xFF805AD5);

    // Left Wing
    final leftWingRect = Rect.fromLTWH(w * 0.16, h * 0.46, w * 0.24, h * 0.38);
    canvas.drawRRect(RRect.fromRectAndRadius(leftWingRect, const Radius.circular(4)), wallBasePaint);

    // Right Wing
    final rightWingRect = Rect.fromLTWH(w * 0.60, h * 0.46, w * 0.24, h * 0.38);
    canvas.drawRRect(RRect.fromRectAndRadius(rightWingRect, const Radius.circular(4)), wallBasePaint);

    // Center Main Hall & Tower
    final centerTowerRect = Rect.fromLTWH(w * 0.34, h * 0.36, w * 0.32, h * 0.48);
    canvas.drawRRect(RRect.fromRectAndRadius(centerTowerRect, const Radius.circular(4)), Paint()..color = const Color(0xFFE9D5FF));

    // Side Roofs (Pitched)
    final leftRoof = Path()
      ..moveTo(w * 0.13, h * 0.46)
      ..lineTo(w * 0.28, h * 0.34)
      ..lineTo(w * 0.41, h * 0.46)
      ..close();
    canvas.drawPath(leftRoof, wallRoofPaint);

    final rightRoof = Path()
      ..moveTo(w * 0.59, h * 0.46)
      ..lineTo(w * 0.72, h * 0.34)
      ..lineTo(w * 0.87, h * 0.46)
      ..close();
    canvas.drawPath(rightRoof, wallRoofPaint);

    // Central Tower Roof / Cupola
    final towerRoof = Path()
      ..moveTo(w * 0.31, h * 0.36)
      ..lineTo(w * 0.50, h * 0.18)
      ..lineTo(w * 0.69, h * 0.36)
      ..close();
    canvas.drawPath(towerRoof, Paint()..color = const Color(0xFF553C9A));

    // Little Flag on Tower
    final polePaint = Paint()
      ..color = const Color(0xFFCBD5E1)
      ..strokeWidth = 2;
    canvas.drawLine(Offset(w * 0.5, h * 0.18), Offset(w * 0.5, h * 0.08), polePaint);
    final flagPath = Path()
      ..moveTo(w * 0.5, h * 0.08)
      ..lineTo(w * 0.62, h * 0.12)
      ..lineTo(w * 0.5, h * 0.16)
      ..close();
    canvas.drawPath(flagPath, Paint()..color = const Color(0xFFEF4444));

    // Clock Face in Center Pediment
    final clockBg = Paint()..color = Colors.white;
    canvas.drawCircle(Offset(w * 0.5, h * 0.28), w * 0.045, clockBg);
    final clockBorder = Paint()
      ..color = const Color(0xFF4C1D95)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    canvas.drawCircle(Offset(w * 0.5, h * 0.28), w * 0.045, clockBorder);
    final clockHands = Paint()
      ..color = const Color(0xFF1E1B4B)
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(w * 0.5, h * 0.28), Offset(w * 0.5, h * 0.25), clockHands);
    canvas.drawLine(Offset(w * 0.5, h * 0.28), Offset(w * 0.525, h * 0.28), clockHands);

    // Windows on Left Wing (2 rows of 2)
    final winPaint = Paint()..color = const Color(0xFF93C5FD);
    final winFrame = Paint()
      ..color = const Color(0xFF3B82F6)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;

    void drawWindow(double x, double y, double ww, double hh) {
      final r = RRect.fromRectAndRadius(Rect.fromLTWH(x, y, ww, hh), const Radius.circular(2));
      canvas.drawRRect(r, winPaint);
      canvas.drawRRect(r, winFrame);
    }

    // Left Wing Windows
    drawWindow(w * 0.19, h * 0.52, w * 0.065, h * 0.08);
    drawWindow(w * 0.29, h * 0.52, w * 0.065, h * 0.08);
    drawWindow(w * 0.19, h * 0.66, w * 0.065, h * 0.08);
    drawWindow(w * 0.29, h * 0.66, w * 0.065, h * 0.08);

    // Right Wing Windows
    drawWindow(w * 0.64, h * 0.52, w * 0.065, h * 0.08);
    drawWindow(w * 0.74, h * 0.52, w * 0.065, h * 0.08);
    drawWindow(w * 0.64, h * 0.66, w * 0.065, h * 0.08);
    drawWindow(w * 0.74, h * 0.66, w * 0.065, h * 0.08);

    // Center Hall Pillars & Entrance
    final pillarPaint = Paint()..color = Colors.white;
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.38, h * 0.44, w * 0.035, h * 0.34), const Radius.circular(2)), pillarPaint);
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.585, h * 0.44, w * 0.035, h * 0.34), const Radius.circular(2)), pillarPaint);

    // Grand Entrance Arch & Door
    final doorArch = Path()
      ..moveTo(w * 0.44, h * 0.78)
      ..lineTo(w * 0.44, h * 0.62)
      ..quadraticBezierTo(w * 0.5, h * 0.56, w * 0.56, h * 0.62)
      ..lineTo(w * 0.56, h * 0.78)
      ..close();
    canvas.drawPath(doorArch, Paint()..color = const Color(0xFF312E81));

    // Steps
    final stepPaint = Paint()..color = const Color(0xFFE2E8F0);
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.40, h * 0.78, w * 0.20, h * 0.03), const Radius.circular(1)), stepPaint);
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.37, h * 0.81, w * 0.26, h * 0.03), const Radius.circular(1)), stepPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// 3D-styled Wallet / Fee Briefcase Illustration.
class Wallet3DIllustration extends StatelessWidget {
  final double size;
  const Wallet3DIllustration({super.key, this.size = 90});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _WalletPainter()),
    );
  }
}

class _WalletPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // Soft drop shadow
    final shadowPaint = Paint()
      ..color = const Color(0x33000000)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);
    canvas.drawOval(
      Rect.fromCenter(center: Offset(w * 0.5, h * 0.86), width: w * 0.75, height: h * 0.2),
      shadowPaint,
    );

    // Wallet body (rounded pouch / briefcase in orange/gold)
    final bodyPaint = Paint()..color = const Color(0xFFF59E0B);
    final flapPaint = Paint()..color = const Color(0xFFD97706);
    final highlightPaint = Paint()..color = const Color(0xFFFDE68A);

    // Main wallet rect
    final walletRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.18, h * 0.32, w * 0.64, h * 0.48),
      const Radius.circular(14),
    );
    canvas.drawRRect(walletRect, bodyPaint);

    // Flap
    final flapPath = Path()
      ..moveTo(w * 0.18, h * 0.42)
      ..lineTo(w * 0.82, h * 0.42)
      ..lineTo(w * 0.78, h * 0.64)
      ..quadraticBezierTo(w * 0.50, h * 0.72, w * 0.22, h * 0.64)
      ..close();
    canvas.drawPath(flapPath, flapPaint);

    // Gold buckle clasp
    final bucklePaint = Paint()..color = const Color(0xFFFEF3C7);
    canvas.drawCircle(Offset(w * 0.5, h * 0.60), w * 0.07, bucklePaint);
    canvas.drawCircle(Offset(w * 0.5, h * 0.60), w * 0.04, Paint()..color = const Color(0xFFB45309));

    // Floating Coins behind/above
    final coinPaint = Paint()..color = const Color(0xFFFBBF24);
    final coinBorder = Paint()
      ..color = const Color(0xFFD97706)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;

    // Coin 1 (Left top)
    canvas.drawCircle(Offset(w * 0.32, h * 0.24), w * 0.12, coinPaint);
    canvas.drawCircle(Offset(w * 0.32, h * 0.24), w * 0.12, coinBorder);
    // Coin 2 (Right top)
    canvas.drawCircle(Offset(w * 0.68, h * 0.20), w * 0.15, coinPaint);
    canvas.drawCircle(Offset(w * 0.68, h * 0.20), w * 0.15, coinBorder);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// 3D-styled Homework / Notebook Illustration.
class Notebook3DIllustration extends StatelessWidget {
  final double size;
  const Notebook3DIllustration({super.key, this.size = 80});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _NotebookPainter()),
    );
  }
}

class _NotebookPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // Soft drop shadow
    final shadowPaint = Paint()
      ..color = const Color(0x221E1B4B)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);
    canvas.drawOval(
      Rect.fromCenter(center: Offset(w * 0.5, h * 0.86), width: w * 0.7, height: h * 0.18),
      shadowPaint,
    );

    // Book cover (blue gradient)
    final coverPaint = Paint()..color = const Color(0xFF6366F1);
    final pagesPaint = Paint()..color = Colors.white;

    // Slanted notebook shape
    final bookPath = Path()
      ..moveTo(w * 0.22, h * 0.20)
      ..lineTo(w * 0.78, h * 0.14)
      ..lineTo(w * 0.84, h * 0.76)
      ..lineTo(w * 0.28, h * 0.82)
      ..close();
    canvas.drawPath(bookPath, coverPaint);

    final pagePath = Path()
      ..moveTo(w * 0.28, h * 0.23)
      ..lineTo(w * 0.74, h * 0.18)
      ..lineTo(w * 0.79, h * 0.72)
      ..lineTo(w * 0.33, h * 0.77)
      ..close();
    canvas.drawPath(pagePath, pagesPaint);

    // Ruled lines on page
    final linePaint = Paint()
      ..color = const Color(0xFFCBD5E1)
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(w * 0.38, h * 0.32), Offset(w * 0.68, h * 0.29), linePaint);
    canvas.drawLine(Offset(w * 0.39, h * 0.42), Offset(w * 0.69, h * 0.39), linePaint);
    canvas.drawLine(Offset(w * 0.40, h * 0.52), Offset(w * 0.70, h * 0.49), linePaint);

    // Checkmark on page
    final checkPaint = Paint()
      ..color = const Color(0xFF10B981)
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    final checkPath = Path()
      ..moveTo(w * 0.42, h * 0.64)
      ..lineTo(w * 0.48, h * 0.69)
      ..lineTo(w * 0.60, h * 0.58);
    canvas.drawPath(checkPath, checkPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Circular Gauge for Attendance Rate.
class CircularAttendanceGauge extends StatelessWidget {
  final double percentage;
  final double size;

  const CircularAttendanceGauge({
    super.key,
    required this.percentage,
    this.size = 110,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          CustomPaint(
            size: Size(size, size),
            painter: _GaugePainter(percentage: percentage),
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '${percentage.toStringAsFixed(0)}%',
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF0F172A),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _GaugePainter extends CustomPainter {
  final double percentage;
  _GaugePainter({required this.percentage});

  @override
  void paint(Canvas canvas, Size size) {
    final strokeWidth = size.width * 0.12;
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (size.width - strokeWidth) / 2;

    // Track
    final trackPaint = Paint()
      ..color = const Color(0xFFEEF2F6)
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;
    canvas.drawCircle(center, radius, trackPaint);

    // Active progress arc with teal/emerald gradient
    final sweepAngle = (percentage / 100.0).clamp(0.0, 1.0) * 2 * math.pi;
    final progressPaint = Paint()
      ..shader = const SweepGradient(
        colors: [Color(0xFF06B6D4), Color(0xFF10B981), Color(0xFF059669)],
        startAngle: 0,
        endAngle: 2 * math.pi,
      ).createShader(Rect.fromCircle(center: center, radius: radius))
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      sweepAngle,
      false,
      progressPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _GaugePainter oldDelegate) => oldDelegate.percentage != percentage;
}

/// Smooth Sparkline Curve for Attendance Trend.
class SparklineCurve extends StatelessWidget {
  final double width;
  final double height;
  const SparklineCurve({super.key, this.width = 120, this.height = 40});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      height: height,
      child: CustomPaint(painter: _SparklinePainter()),
    );
  }
}

class _SparklinePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final path = Path()
      ..moveTo(0, h * 0.7)
      ..cubicTo(w * 0.25, h * 0.8, w * 0.4, h * 0.2, w * 0.65, h * 0.45)
      ..cubicTo(w * 0.8, h * 0.65, w * 0.9, h * 0.15, w, h * 0.2);

    // Gradient fill under curve
    final fillPath = Path.from(path)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();

    final fillPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          const Color(0xFF10B981).withValues(alpha: 0.25),
          const Color(0xFF10B981).withValues(alpha: 0.0),
        ],
      ).createShader(Rect.fromLTWH(0, 0, w, h));
    canvas.drawPath(fillPath, fillPaint);

    final linePaint = Paint()
      ..color = const Color(0xFF10B981)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(path, linePaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
