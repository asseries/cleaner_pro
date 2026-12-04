import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme.dart';

/// Sekin harakatlanadigan gradient "aurora" fon.
class AuroraBackground extends StatefulWidget {
  const AuroraBackground({super.key, required this.child, this.intensity = 1});

  final Widget child;

  /// Skaner paytida kuchaytiriladi.
  final double intensity;

  @override
  State<AuroraBackground> createState() => _AuroraBackgroundState();
}

class _AuroraBackgroundState extends State<AuroraBackground>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 24),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Positioned.fill(
          child: DecoratedBox(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [AppColors.bgAlt, AppColors.bg],
              ),
            ),
          ),
        ),
        Positioned.fill(
          child: AnimatedBuilder(
            animation: _c,
            builder: (_, _) => TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: widget.intensity),
              duration: const Duration(milliseconds: 700),
              builder: (_, intensity, _) =>
                  CustomPaint(painter: _AuroraPainter(_c.value, intensity)),
            ),
          ),
        ),
        Positioned.fill(child: widget.child),
      ],
    );
  }
}

class _AuroraPainter extends CustomPainter {
  _AuroraPainter(this.t, this.intensity);

  final double t;
  final double intensity;

  @override
  void paint(Canvas canvas, Size size) {
    final blobs = [
      (AppColors.accent2, 0.0, 0.42),
      (AppColors.accent, 0.33, 0.5),
      (const Color(0xFFFF7AC6), 0.66, 0.36),
    ];

    for (final (color, phase, radiusFactor) in blobs) {
      final angle = (t + phase) * 2 * math.pi;
      final cx = size.width * (0.5 + 0.34 * math.cos(angle));
      final cy = size.height * (0.45 + 0.36 * math.sin(angle * 1.3));
      final radius = size.shortestSide * radiusFactor;
      final paint = Paint()
        ..shader = RadialGradient(
          colors: [
            color.withValues(alpha: 0.26 * intensity),
            color.withValues(alpha: 0),
          ],
        ).createShader(Rect.fromCircle(center: Offset(cx, cy), radius: radius));
      canvas.drawCircle(Offset(cx, cy), radius, paint);
    }
  }

  @override
  bool shouldRepaint(_AuroraPainter old) =>
      old.t != t || old.intensity != intensity;
}
