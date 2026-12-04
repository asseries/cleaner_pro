import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme.dart';

/// Markaziy animatsiyali orb: aylanuvchi yoylar, pulsatsiya va progress halqasi.
class ScanOrb extends StatefulWidget {
  const ScanOrb({
    super.key,
    required this.size,
    required this.scanning,
    required this.progress,
    required this.centerTop,
    required this.centerBottom,
    this.accent = AppColors.accent2,
    this.onTap,
  });

  final double size;
  final bool scanning;
  final double progress;
  final String centerTop;
  final String centerBottom;
  final Color accent;
  final VoidCallback? onTap;

  @override
  State<ScanOrb> createState() => _ScanOrbState();
}

class _ScanOrbState extends State<ScanOrb> with TickerProviderStateMixin {
  late final AnimationController _spin = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 8),
  )..repeat();

  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 3),
  )..repeat(reverse: true);

  bool _hover = false;

  @override
  void dispose() {
    _spin.dispose();
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: widget.onTap != null
          ? SystemMouseCursors.click
          : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: _hover && widget.onTap != null ? 1.03 : 1,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
          child: SizedBox(
            width: widget.size,
            height: widget.size,
            child: AnimatedBuilder(
              animation: Listenable.merge([_spin, _pulse]),
              builder: (context, child) {
                return CustomPaint(
                  painter: _OrbPainter(
                    spin: _spin.value,
                    pulse: _pulse.value,
                    scanning: widget.scanning,
                    progress: widget.progress,
                    accent: widget.accent,
                  ),
                  child: child,
                );
              },
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 350),
                      transitionBuilder: (c, a) => FadeTransition(
                        opacity: a,
                        child: SlideTransition(
                          position: Tween(
                            begin: const Offset(0, 0.25),
                            end: Offset.zero,
                          ).animate(a),
                          child: c,
                        ),
                      ),
                      child: Text(
                        widget.centerTop,
                        key: ValueKey(widget.centerTop),
                        style: TextStyle(
                          fontSize: widget.size * 0.15,
                          fontWeight: FontWeight.w200,
                          height: 1,
                          letterSpacing: -1,
                          color: AppColors.text,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      width: widget.size * 0.74,
                      child: Text(
                        widget.centerBottom,
                        textAlign: TextAlign.center,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: AppColors.textDim,
                          height: 1.35,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _OrbPainter extends CustomPainter {
  _OrbPainter({
    required this.spin,
    required this.pulse,
    required this.scanning,
    required this.progress,
    required this.accent,
  });

  final double spin;
  final double pulse;
  final bool scanning;
  final double progress;
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final r = size.shortestSide / 2;

    // Ichki nur.
    canvas.drawCircle(
      center,
      r * (0.72 + 0.05 * pulse),
      Paint()
        ..shader = RadialGradient(
          colors: [
            accent.withValues(alpha: scanning ? 0.22 : 0.12),
            accent.withValues(alpha: 0),
          ],
        ).createShader(Rect.fromCircle(center: center, radius: r * 0.9)),
    );

    // Statik halqalar.
    for (final f in [0.72, 0.86]) {
      canvas.drawCircle(
        center,
        r * f,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = AppColors.stroke,
      );
    }

    // Aylanuvchi yoylar.
    final arcs = [
      (0.94, 0.9, 2.2, 1.0),
      (0.86, -1.4, 1.1, 0.55),
      (0.78, 2.1, 0.7, 0.35),
    ];
    for (final (rf, speed, sweep, alpha) in arcs) {
      final rect = Rect.fromCircle(center: center, radius: r * rf);
      final start = spin * 2 * math.pi * speed;
      canvas.drawArc(
        rect,
        start,
        sweep,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = 2
          ..shader = SweepGradient(
            startAngle: start,
            endAngle: start + sweep,
            colors: [
              accent.withValues(alpha: 0),
              accent.withValues(alpha: alpha * (scanning ? 0.9 : 0.35)),
            ],
          ).createShader(rect),
      );
    }

    // Progress halqasi.
    if (progress > 0) {
      final rect = Rect.fromCircle(center: center, radius: r * 0.94);
      canvas.drawArc(
        rect,
        -math.pi / 2,
        2 * math.pi * progress.clamp(0.0, 1.0),
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = 4
          ..shader = const LinearGradient(
            colors: [AppColors.accent2, AppColors.accent],
          ).createShader(rect),
      );
    }

    // Skaner paytidagi tarqoq nuqtalar.
    if (scanning) {
      final dot = Paint()..color = accent.withValues(alpha: 0.75);
      for (var i = 0; i < 12; i++) {
        final a = spin * 2 * math.pi * 1.6 + i * (math.pi / 6);
        final rr = r * (0.4 + 0.34 * ((i * 7 % 10) / 10));
        canvas.drawCircle(
          center + Offset(math.cos(a) * rr, math.sin(a) * rr),
          1.6,
          dot,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_OrbPainter old) =>
      old.spin != spin ||
      old.pulse != pulse ||
      old.scanning != scanning ||
      old.progress != progress ||
      old.accent != accent;
}
