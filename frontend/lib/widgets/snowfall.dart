import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

/// Gentle falling snow for the big picture home in Christmas season.
///
/// Two depths: far flakes are small, dim and slow; near ones bigger, brighter
/// and a little faster, each swaying on its own. Everything is one
/// CustomPainter driven by a Ticker inside a RepaintBoundary, so the rest of
/// the screen never repaints for it. Always moving — nothing sits still long
/// enough to mark the OLED.
class Snowfall extends StatefulWidget {
  const Snowfall({super.key, this.count = 150, this.seed = 1225});

  final int count;
  final int seed;

  @override
  State<Snowfall> createState() => _SnowfallState();
}

class _Flake {
  _Flake(Random r)
      : x = r.nextDouble(),
        y = r.nextDouble(),
        depth = r.nextDouble(),
        phase = r.nextDouble() * 2 * pi,
        swayHz = 0.08 + r.nextDouble() * 0.12;

  double x, y; // 0..1 of the canvas
  final double depth; // 0 = far, 1 = near
  final double phase;
  final double swayHz;

  double get radius => 1.4 + depth * 3.2; // px on the 1920x1080 canvas
  double get fallPerSec => 0.025 + depth * 0.05; // canvas heights per second
  double get alpha => 0.35 + depth * 0.5;
}

class _SnowfallState extends State<Snowfall> with SingleTickerProviderStateMixin {
  late final List<_Flake> _flakes;
  late final Ticker _ticker;
  final _time = ValueNotifier<double>(0);
  Duration _last = Duration.zero;

  @override
  void initState() {
    super.initState();
    final r = Random(widget.seed);
    _flakes = List.generate(widget.count, (_) => _Flake(r));
    _ticker = createTicker(_tick)..start();
  }

  void _tick(Duration now) {
    final dt = ((now - _last).inMicroseconds / 1e6).clamp(0.0, 0.1);
    _last = now;
    for (final f in _flakes) {
      f.y += f.fallPerSec * dt;
      if (f.y > 1.02) {
        f.y = -0.02;
        f.x = (f.x + 0.37) % 1.0; // re-enter somewhere else
      }
    }
    _time.value = now.inMicroseconds / 1e6;
  }

  @override
  void dispose() {
    _ticker.dispose();
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: RepaintBoundary(
          child: CustomPaint(
            painter: _SnowPainter(_flakes, _time),
            size: Size.infinite,
          ),
        ),
      );
}

class _SnowPainter extends CustomPainter {
  _SnowPainter(this.flakes, this.time) : super(repaint: time);

  final List<_Flake> flakes;
  final ValueNotifier<double> time;
  final _paint = Paint()..isAntiAlias = true;

  @override
  void paint(Canvas canvas, Size size) {
    final t = time.value;
    for (final f in flakes) {
      final sway = sin(t * 2 * pi * f.swayHz + f.phase) * (6 + f.depth * 14);
      _paint.color = Colors.white.withValues(alpha: f.alpha);
      canvas.drawCircle(
        Offset(f.x * size.width + sway, f.y * size.height),
        f.radius,
        _paint,
      );
    }
  }

  @override
  bool shouldRepaint(_SnowPainter old) => false; // repaints via `time`
}
