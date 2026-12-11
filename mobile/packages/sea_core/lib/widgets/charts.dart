import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';

void _label(Canvas canvas, String text, Offset at, TextStyle style, {bool center = true}) {
  final painter = TextPainter(text: TextSpan(text: text, style: style), textDirection: TextDirection.ltr, maxLines: 1, ellipsis: '…')
    ..layout(maxWidth: 70);
  painter.paint(canvas, center ? at - Offset(painter.width / 2, 0) : at);
}

/// Simple vertical bars with value on top and label below.
class BarChartView extends StatelessWidget {
  const BarChartView({super.key, required this.labels, required this.values, this.color = Brand.blue, this.height = 170});

  final List<String> labels;
  final List<double> values;
  final Color color;
  final double height;

  @override
  Widget build(BuildContext context) {
    final ink = Theme.of(context).colorScheme.onSurface;
    if (values.isEmpty) return SizedBox(height: 60, child: Center(child: Text('No data yet', style: TextStyle(color: ink.withValues(alpha: 0.6)))));
    return SizedBox(
      height: height,
      width: double.infinity,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 900),
        curve: Curves.easeOutCubic,
        builder: (context, grow, _) => CustomPaint(painter: _Bars(labels, values, color, ink, grow)),
      ),
    );
  }
}

class _Bars extends CustomPainter {
  _Bars(this.labels, this.values, this.color, this.ink, [this.grow = 1]);

  final List<String> labels;
  final List<double> values;
  final Color color;
  final Color ink;
  final double grow;

  @override
  void paint(Canvas canvas, Size size) {
    final top = 18.0, bottom = 20.0;
    final high = values.fold<double>(1, math.max);
    final slot = size.width / values.length;
    final width = math.min(slot * 0.6, 44.0);
    final style = TextStyle(fontSize: 11, color: ink, fontWeight: FontWeight.w700);
    for (var i = 0; i < values.length; i++) {
      final h = (size.height - top - bottom) * (values[i] / high) * grow;
      final x = slot * i + slot / 2;
      final rect = RRect.fromRectAndRadius(Rect.fromLTWH(x - width / 2, size.height - bottom - h, width, math.max(h, 2)), const Radius.circular(10));
      final track = RRect.fromRectAndRadius(Rect.fromLTWH(x - width / 2, top, width, size.height - top - bottom), const Radius.circular(14));
      canvas.drawRRect(track, Paint()..color = color.withValues(alpha: 0.16));
      canvas.drawRRect(RRect.fromRectAndRadius(rect.outerRect, const Radius.circular(14)), Paint()..color = color);
      _label(canvas, values[i] == values[i].roundToDouble() ? values[i].toStringAsFixed(0) : values[i].toStringAsFixed(1), Offset(x, size.height - bottom - h - 15), style);
      if (i < labels.length) _label(canvas, labels[i], Offset(x, size.height - 16), style.copyWith(fontWeight: FontWeight.w500));
    }
  }

  @override
  bool shouldRepaint(_Bars old) => old.values != values || old.labels != labels || old.grow != grow;
}

/// Line with dots. [top] fixes the scale (for example 10 for scores out of ten).
class LineChartView extends StatelessWidget {
  const LineChartView({super.key, required this.labels, required this.values, this.top, this.color = Brand.orange, this.height = 160});

  final List<String> labels;
  final List<double> values;
  final double? top;
  final Color color;
  final double height;

  @override
  Widget build(BuildContext context) {
    final ink = Theme.of(context).colorScheme.onSurface;
    if (values.isEmpty) return SizedBox(height: 60, child: Center(child: Text('No data yet', style: TextStyle(color: ink.withValues(alpha: 0.6)))));
    return SizedBox(
      height: height,
      width: double.infinity,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 1000),
        curve: Curves.easeOutCubic,
        builder: (context, draw, _) => CustomPaint(painter: _Line(labels, values, top, color, ink, draw)),
      ),
    );
  }
}

class _Line extends CustomPainter {
  _Line(this.labels, this.values, this.top, this.color, this.ink, [this.draw = 1]);

  final List<String> labels;
  final List<double> values;
  final double? top;
  final Color color;
  final Color ink;
  final double draw;

  @override
  void paint(Canvas canvas, Size size) {
    const pad = 22.0, below = 20.0;
    final high = top ?? values.fold<double>(1, math.max);
    final step = values.length == 1 ? 0.0 : (size.width - pad * 2) / (values.length - 1);
    Offset at(int i) => Offset(values.length == 1 ? size.width / 2 : pad + step * i, 14 + (size.height - 14 - below) * (1 - values[i] / high * draw));
    canvas.drawLine(Offset(0, size.height - below), Offset(size.width, size.height - below), Paint()..color = ink.withValues(alpha: 0.15));
    final path = Path()..moveTo(at(0).dx, at(0).dy);
    for (var i = 1; i < values.length; i++) {
      path.lineTo(at(i).dx, at(i).dy);
    }
    canvas.drawPath(path, Paint()..color = color..style = PaintingStyle.stroke..strokeWidth = 4..strokeJoin = StrokeJoin.round);
    final style = TextStyle(fontSize: 11, color: ink, fontWeight: FontWeight.w700);
    for (var i = 0; i < values.length; i++) {
      canvas.drawCircle(at(i), 6, Paint()..color = Colors.white);
      canvas.drawCircle(at(i), 4, Paint()..color = color);
      _label(canvas, values[i].toStringAsFixed(values[i] == values[i].roundToDouble() ? 0 : 1), at(i) - const Offset(0, 20), style);
      if (i < labels.length) _label(canvas, labels[i], Offset(at(i).dx, size.height - 16), style.copyWith(fontWeight: FontWeight.w500));
    }
  }

  @override
  bool shouldRepaint(_Line old) => old.values != values || old.draw != draw;
}

/// Circular gauge from 0 to 100.
class RingGauge extends StatelessWidget {
  const RingGauge(this.percent, {super.key, this.label, this.color = Brand.blue, this.size = 110});

  final double? percent;
  final String? label;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final value = (percent ?? 0).clamp(0, 100).toDouble();
    return SizedBox(
      width: size,
      height: size,
      child: Stack(alignment: Alignment.center, children: [
        SizedBox(width: size, height: size, child: TweenAnimationBuilder<double>(tween: Tween(begin: 0, end: value / 100), duration: const Duration(milliseconds: 1000), curve: Curves.easeOutCubic, builder: (context, v, _) => CircularProgressIndicator(value: v, strokeWidth: 12, strokeCap: StrokeCap.round, color: color, backgroundColor: color.withValues(alpha: 0.15)))),
        Column(mainAxisSize: MainAxisSize.min, children: [
          Text(percent == null ? '—' : percent!.toStringAsFixed(0), style: TextStyle(fontSize: size / 3.2, fontWeight: FontWeight.w800)),
          if (label != null) Text(label!, style: const TextStyle(fontSize: 11)),
        ]),
      ]),
    );
  }
}
