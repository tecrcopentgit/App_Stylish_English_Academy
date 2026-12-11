import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';

/// Colours for one planet: sea and land tones plus how much of the surface is land.
class PlanetStyle {
  const PlanetStyle(this.sea, this.land, this.landAmount, this.seed);

  final Color sea;
  final Color land;
  final double landAmount; // higher means more land
  final int seed;

  static const earth = PlanetStyle(Color(0xFF2F6FDE), Color(0xFF35C46A), 0.15, 3);
  static const mars = PlanetStyle(Color(0xFFE2662C), Color(0xFFB5381E), 0.0, 11);
  static const ice = PlanetStyle(Color(0xFFBFDDF5), Color(0xFFFFFFFF), 0.25, 7);
  static const violet = PlanetStyle(Color(0xFF6D55E8), Color(0xFFB59CFF), 0.05, 19);
  static const gold = PlanetStyle(Color(0xFFFFB300), Color(0xFFFF7A1A), 0.0, 23);
  static const all = [earth, mars, ice, violet, gold];

  /// The same course always gets the same planet.
  static PlanetStyle forKey(String key) => all[key.codeUnits.fold<int>(0, (a, b) => a + b) % all.length];
}

/// A low-poly planet drawn from triangles, lit from the top left. Floats gently when [float] is true.
class Planet extends StatefulWidget {
  const Planet({super.key, this.size = 120, this.style = PlanetStyle.earth, this.float = true, this.phase = 0});

  final double size;
  final PlanetStyle style;
  final bool float;
  final double phase;

  @override
  State<Planet> createState() => _PlanetState();
}

class _PlanetState extends State<Planet> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 6), value: widget.phase)..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final sphere = RepaintBoundary(
      child: CustomPaint(size: Size.square(widget.size), painter: _PlanetPainter(widget.style)),
    );
    if (!widget.float) return sphere;
    return AnimatedBuilder(
      animation: _c,
      builder: (context, child) => Transform.translate(offset: Offset(0, widget.size * 0.05 * (Curves.easeInOut.transform(_c.value) - 0.5)), child: child),
      child: sphere,
    );
  }
}

class _PlanetPainter extends CustomPainter {
  _PlanetPainter(this.style);

  final PlanetStyle style;

  Color _shade(Color c, double lightness) {
    final hsl = HSLColor.fromColor(c);
    return hsl.withLightness((hsl.lightness * lightness).clamp(0.05, 0.95)).toColor();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width / 2;
    final centre = Offset(r, r);
    canvas.save();
    canvas.clipPath(Path()..addOval(Rect.fromCircle(center: centre, radius: r)));
    canvas.drawCircle(centre, r, Paint()..color = style.sea);
    final rnd = math.Random(style.seed);
    const n = 9;
    final points = [
      for (var j = 0; j <= n; j++)
        [
          for (var i = 0; i <= n; i++)
            Offset(
              centre.dx + ((i / n) * 2 - 1) * r * 1.15 + (i == 0 || i == n ? 0 : (rnd.nextDouble() - 0.5) * r * 0.2),
              centre.dy + ((j / n) * 2 - 1) * r * 1.15 + (j == 0 || j == n ? 0 : (rnd.nextDouble() - 0.5) * r * 0.2),
            ),
        ],
    ];
    void facet(Offset a, Offset b, Offset c) {
      final m = Offset((a.dx + b.dx + c.dx) / 3, (a.dy + b.dy + c.dy) / 3);
      final u = (m - centre) / r;
      final land = math.sin(u.dx * 3.1 + style.seed) + math.sin(u.dy * 2.3 + style.seed * 1.7) + 0.6 * math.sin((u.dx + u.dy) * 4.2 + style.seed * 0.5);
      final isLand = land > 0.9 - style.landAmount * 2;
      final light = 1.12 - 0.32 * ((m - (centre + Offset(-r * 0.4, -r * 0.45))).distance / (r * 1.5)) + (rnd.nextDouble() - 0.5) * 0.14;
      final paint = Paint()
        ..color = _shade(isLand ? style.land : style.sea, light)
        ..style = PaintingStyle.fill
        ..isAntiAlias = true;
      final path = Path()..moveTo(a.dx, a.dy)..lineTo(b.dx, b.dy)..lineTo(c.dx, c.dy)..close();
      canvas.drawPath(path, paint);
      canvas.drawPath(path, paint..style = PaintingStyle.stroke..strokeWidth = 0.8);
    }

    for (var j = 0; j < n; j++) {
      for (var i = 0; i < n; i++) {
        facet(points[j][i], points[j][i + 1], points[j + 1][i]);
        facet(points[j][i + 1], points[j + 1][i + 1], points[j + 1][i]);
      }
    }
    // soft shading so it reads as a ball
    canvas.drawCircle(
      centre,
      r,
      Paint()..shader = RadialGradient(center: const Alignment(-0.4, -0.45), radius: 1.1, colors: [Colors.white.withValues(alpha: 0.18), Colors.transparent, Colors.black.withValues(alpha: 0.32)], stops: const [0, 0.5, 1]).createShader(Rect.fromCircle(center: centre, radius: r)),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PlanetPainter old) => old.style != style;
}

/// A small cartoon rocket with a flickering flame.
class Rocket extends StatefulWidget {
  const Rocket({super.key, this.size = 64});

  final double size;

  @override
  State<Rocket> createState() => _RocketState();
}

class _RocketState extends State<Rocket> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        builder: (context, _) => Transform.translate(
          offset: Offset(3 * (_c.value - 0.5), -5 * _c.value),
          child: Transform.rotate(angle: 0.65, child: CustomPaint(size: Size(widget.size, widget.size * 1.5), painter: _RocketPainter(_c.value))),
        ),
      );
}

class _RocketPainter extends CustomPainter {
  _RocketPainter(this.flame);

  final double flame;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final fire = Path()
      ..moveTo(w * 0.34, h * 0.78)
      ..quadraticBezierTo(w * 0.5, h * (0.95 + 0.12 * flame), w * 0.66, h * 0.78)
      ..close();
    canvas.drawPath(fire, Paint()..color = Brand.sun);
    final fireCore = Path()
      ..moveTo(w * 0.42, h * 0.78)
      ..quadraticBezierTo(w * 0.5, h * (0.88 + 0.07 * flame), w * 0.58, h * 0.78)
      ..close();
    canvas.drawPath(fireCore, Paint()..color = Brand.orange);
    // fins
    final fins = Paint()..color = Brand.coral;
    canvas.drawPath(Path()..moveTo(w * 0.3, h * 0.5)..lineTo(w * 0.05, h * 0.78)..lineTo(w * 0.34, h * 0.72)..close(), fins);
    canvas.drawPath(Path()..moveTo(w * 0.7, h * 0.5)..lineTo(w * 0.95, h * 0.78)..lineTo(w * 0.66, h * 0.72)..close(), fins);
    // body
    final body = Path()
      ..moveTo(w * 0.5, h * 0.02)
      ..cubicTo(w * 0.86, h * 0.2, w * 0.8, h * 0.62, w * 0.7, h * 0.8)
      ..lineTo(w * 0.3, h * 0.8)
      ..cubicTo(w * 0.2, h * 0.62, w * 0.14, h * 0.2, w * 0.5, h * 0.02)
      ..close();
    canvas.drawPath(body, Paint()..color = Colors.white);
    canvas.drawPath(
      Path()..moveTo(w * 0.5, h * 0.02)..cubicTo(w * 0.7, h * 0.1, w * 0.78, h * 0.2, w * 0.8, h * 0.28)..lineTo(w * 0.2, h * 0.28)..cubicTo(w * 0.22, h * 0.2, w * 0.3, h * 0.1, w * 0.5, h * 0.02)..close(),
      Paint()..color = Brand.coral,
    );
    canvas.drawCircle(Offset(w * 0.5, h * 0.47), w * 0.15, Paint()..color = Brand.ink.withValues(alpha: 0.12));
    canvas.drawCircle(Offset(w * 0.5, h * 0.47), w * 0.12, Paint()..color = Brand.sky);
    canvas.drawCircle(Offset(w * 0.46, h * 0.44), w * 0.035, Paint()..color = Colors.white.withValues(alpha: 0.8));
  }

  @override
  bool shouldRepaint(_RocketPainter old) => old.flame != flame;
}

/// Night-sky background: indigo gradient, faint orbit rings, twinkling stars and a few coloured dots.
class SpaceBackdrop extends StatefulWidget {
  const SpaceBackdrop({super.key, this.rings = true});

  final bool rings;

  @override
  State<SpaceBackdrop> createState() => _SpaceBackdropState();
}

class _SpaceBackdropState extends State<SpaceBackdrop> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 4))..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Brand.night1, Brand.night2, Brand.night3])),
        child: AnimatedBuilder(
          animation: _c,
          builder: (context, _) => CustomPaint(painter: _StarPainter(_c.value, widget.rings), size: Size.infinite),
        ),
      );
}

class _StarPainter extends CustomPainter {
  _StarPainter(this.t, this.rings);

  final double t;
  final bool rings;

  static const _dots = [Brand.sun, Brand.coral, Brand.teal, Color(0xFF6FD3FF)];

  @override
  void paint(Canvas canvas, Size size) {
    if (rings) {
      final ring = Paint()..color = Colors.white.withValues(alpha: 0.07)..style = PaintingStyle.stroke..strokeWidth = 1;
      canvas.drawCircle(Offset(size.width * 0.5, size.height * 0.62), size.width * 0.62, ring);
      canvas.drawCircle(Offset(size.width * 0.5, size.height * 0.62), size.width * 0.9, ring);
    }
    final rnd = math.Random(5);
    for (var i = 0; i < 46; i++) {
      final x = rnd.nextDouble() * size.width;
      final y = rnd.nextDouble() * size.height;
      final base = 0.25 + rnd.nextDouble() * 0.5;
      final twinkle = (math.sin((t + i * 0.13) * math.pi) + 1) / 2;
      canvas.drawCircle(Offset(x, y), 0.8 + rnd.nextDouble() * 1.1, Paint()..color = Colors.white.withValues(alpha: (base * (0.4 + 0.6 * twinkle)).clamp(0.05, 1.0).toDouble()));
    }
    for (var i = 0; i < 5; i++) {
      final x = rnd.nextDouble() * size.width;
      final y = rnd.nextDouble() * size.height;
      canvas.drawCircle(Offset(x, y + 4 * (t - 0.5)), 4 + rnd.nextDouble() * 4, Paint()..color = _dots[i % _dots.length].withValues(alpha: 0.9));
    }
  }

  @override
  bool shouldRepaint(_StarPainter old) => old.t != t;
}

/// A night-sky block with rounded bottom corners, used at the top of home screens.
class NightPanel extends StatelessWidget {
  const NightPanel({super.key, required this.child, this.height});

  final Widget child;
  final double? height;

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(40)),
        child: SizedBox(
          height: height,
          child: Stack(children: [const Positioned.fill(child: SpaceBackdrop()), child]),
        ),
      );
}
