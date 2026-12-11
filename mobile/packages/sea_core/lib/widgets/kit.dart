import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';

/// Rounded white card with optional tap. Presses shrink it slightly so it feels tactile.
class SoftCard extends StatelessWidget {
  const SoftCard({super.key, required this.child, this.onTap, this.padding = const EdgeInsets.all(18), this.color});

  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsets padding;
  final Color? color;

  @override
  Widget build(BuildContext context) => FadeSlideIn(
        child: Pressable(
          enabled: onTap != null,
          child: Card(
            color: color,
            clipBehavior: Clip.antiAlias,
            child: InkWell(onTap: onTap, child: Padding(padding: padding, child: child)),
          ),
        ),
      );
}

/// Scales its child down a little while a finger is on it. Does not take part in tap handling.
class Pressable extends StatefulWidget {
  const Pressable({super.key, required this.child, this.enabled = true});

  final Widget child;
  final bool enabled;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return widget.child;
    return Listener(
      onPointerDown: (_) => setState(() => _down = true),
      onPointerUp: (_) => setState(() => _down = false),
      onPointerCancel: (_) => setState(() => _down = false),
      child: AnimatedScale(scale: _down ? 0.97 : 1, duration: const Duration(milliseconds: 120), curve: Curves.easeOut, child: widget.child),
    );
  }
}

/// A soft round shape that drifts up and down slowly. Used behind headers and hero cards.
class FloatShape extends StatefulWidget {
  const FloatShape(this.color, this.size, {super.key, this.phase = 0});

  final Color color;
  final double size;
  final double phase;

  @override
  State<FloatShape> createState() => _FloatShapeState();
}

class _FloatShapeState extends State<FloatShape> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 5), value: widget.phase)..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        builder: (context, _) => Transform.translate(
          offset: Offset(0, 8 * Curves.easeInOut.transform(_c.value) - 4),
          child: Container(width: widget.size, height: widget.size, decoration: BoxDecoration(color: widget.color.withValues(alpha: 0.85), shape: BoxShape.circle)),
        ),
      );
}

/// Big coloured card with drifting shapes, used at the top of home screens.
class HeroCard extends StatelessWidget {
  const HeroCard({super.key, required this.color, required this.child, this.height, this.onTap});

  final Color color;
  final Widget child;
  final double? height;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final soft = Brand.onTone(color) == Colors.white ? Colors.white : Colors.black;
    return FadeSlideIn(
      child: Pressable(
        enabled: onTap != null,
        child: Material(
          color: color,
          borderRadius: BorderRadius.circular(34),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: SizedBox(
              height: height,
              child: Stack(children: [
                Positioned(right: -40, top: -40, child: FloatShape(soft.withValues(alpha: 0.10), 150)),
                Positioned(right: 40, bottom: -30, child: FloatShape(soft.withValues(alpha: 0.08), 90, phase: 0.5)),
                Padding(padding: const EdgeInsets.all(22), child: child),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// Dark round button with an arrow, the "go" control on cards.
class ArrowButton extends StatelessWidget {
  const ArrowButton({super.key, this.onTap, this.light = false, this.size = 52});

  final VoidCallback? onTap;
  final bool light;
  final double size;

  @override
  Widget build(BuildContext context) => Material(
        color: light ? Colors.white : Brand.ink,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(width: size, height: size, child: Icon(Icons.arrow_forward, color: light ? Brand.ink : Colors.white)),
        ),
      );
}

/// Fades and slides its child up once when it first appears. Lists feel alive as cards scroll in.
class FadeSlideIn extends StatelessWidget {
  const FadeSlideIn({super.key, required this.child, this.delay = Duration.zero});

  final Widget child;
  final Duration delay;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 450) + delay,
        curve: Interval(delay.inMilliseconds / (450 + delay.inMilliseconds), 1, curve: Curves.easeOutCubic),
        builder: (context, v, child) => Opacity(opacity: v.clamp(0.0, 1.0).toDouble(), child: Transform.translate(offset: Offset(0, 20 * (1 - v)), child: child)),
        child: child,
      );
}

/// Shows a value like "Rs.12500", "72%" or "34" counting up from zero. Other text is shown as is.
class CountUp extends StatelessWidget {
  const CountUp(this.value, {super.key, this.style});

  final String value;
  final TextStyle? style;

  static final _number = RegExp(r'^(Rs\.)?(\d+(?:\.\d+)?)(%?)$');

  @override
  Widget build(BuildContext context) {
    final m = _number.firstMatch(value);
    if (m == null) return Text(value, style: style);
    final target = double.parse(m.group(2)!);
    final decimals = m.group(2)!.contains('.') ? m.group(2)!.split('.')[1].length : 0;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: target),
      duration: const Duration(milliseconds: 900),
      curve: Curves.easeOutCubic,
      builder: (context, v, _) => Text('${m.group(1) ?? ''}${v.toStringAsFixed(decimals)}${m.group(3)}', style: style),
    );
  }
}

/// Rounded colour tile with an icon, a big number and a label.
class StatTile extends StatelessWidget {
  const StatTile(this.label, this.value, this.tone, {super.key, this.icon});

  final String label;
  final String value;
  final Color tone;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final fg = Brand.onTone(tone);
    return FadeSlideIn(
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: tone, borderRadius: BorderRadius.circular(30)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (icon != null)
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(color: fg.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(12)),
              child: Icon(icon, size: 20, color: fg),
            ),
          const Spacer(),
          FittedBox(fit: BoxFit.scaleDown, child: CountUp(value, style: TextStyle(color: fg, fontSize: 30, fontWeight: FontWeight.w900, letterSpacing: -0.5))),
          Text(label, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: fg.withValues(alpha: 0.85), fontWeight: FontWeight.w600)),
        ]),
      ),
    );
  }
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.action});

  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 10),
        child: Row(children: [
          Expanded(child: Text(text, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800))),
          if (action != null) action!,
        ]),
      );
}

/// Round initial badge in a rotating brand colour.
class Initial extends StatelessWidget {
  const Initial(this.name, {super.key, this.index = 0, this.size = 52});

  final String name;
  final int index;
  final double size;

  @override
  Widget build(BuildContext context) {
    final tone = Brand.tones[index % Brand.tones.length];
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: tone, shape: BoxShape.circle),
      child: Text(name.isEmpty ? '?' : name.characters.first.toUpperCase(),
          style: TextStyle(color: Brand.onTone(tone), fontWeight: FontWeight.w800, fontSize: size / 2.4)),
    );
  }
}

/// Horizontal row of selectable chips.
class ChipRow extends StatelessWidget {
  const ChipRow({super.key, required this.labels, required this.selected, required this.onSelected});

  final List<String> labels;
  final int selected;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 44,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          itemCount: labels.length,
          separatorBuilder: (_, __) => const SizedBox(width: 8),
          itemBuilder: (context, i) => ChoiceChip(
            label: Text(labels[i], style: TextStyle(color: i == selected ? Theme.of(context).colorScheme.onPrimary : null)),
            selected: i == selected,
            onSelected: (_) => onSelected(i),
          ),
        ),
      );
}

/// Horizontal progress bar with a label, used for skills.
class SkillBar extends StatelessWidget {
  const SkillBar(this.label, this.percent, this.tone, {super.key});

  final String label;
  final double percent;
  final Color tone;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text(label[0].toUpperCase() + label.substring(1), style: const TextStyle(fontWeight: FontWeight.w700))),
            Text('${percent.toStringAsFixed(0)}%', style: const TextStyle(fontWeight: FontWeight.w800)),
          ]),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: (percent / 100).clamp(0, 1).toDouble()),
              duration: const Duration(milliseconds: 800),
              curve: Curves.easeOutCubic,
              builder: (context, v, _) => LinearProgressIndicator(value: v, minHeight: 10, color: tone, backgroundColor: tone.withValues(alpha: 0.15)),
            ),
          ),
        ]),
      );
}

void toast(BuildContext context, String text) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text), behavior: SnackBarBehavior.floating));

/// Photo from the server if there is one, otherwise a coloured initial.
class Avatar extends StatelessWidget {
  const Avatar(this.name, {super.key, this.photo, this.index = 0, this.size = 52});

  final String name;
  final String? photo;
  final int index;
  final double size;

  @override
  Widget build(BuildContext context) {
    if (photo == null || photo!.isEmpty) return Initial(name, index: index, size: size);
    return ClipOval(child: Image.network(photo!, width: size, height: size, fit: BoxFit.cover, errorBuilder: (_, __, ___) => Initial(name, index: index, size: size)));
  }
}

/// One label and value line, for detail screens.
class InfoRow extends StatelessWidget {
  const InfoRow(this.label, this.value, {super.key});

  final String label;
  final Object? value;

  @override
  Widget build(BuildContext context) {
    final text = value == null || '$value'.isEmpty ? '—' : '$value';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(width: 120, child: Text(label, style: TextStyle(color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6)))),
        Expanded(child: Text(text, style: const TextStyle(fontWeight: FontWeight.w700))),
      ]),
    );
  }
}

/// Labelled text field with the app's rounded look.
Widget inputField(TextEditingController c, String label, {TextInputType? type, bool obscure = false, int lines = 1, IconData? icon}) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(controller: c, keyboardType: type, obscureText: obscure, maxLines: lines, decoration: InputDecoration(labelText: label, prefixIcon: icon == null ? null : Icon(icon))),
    );

Future<DateTime?> pickDate(BuildContext context, {DateTime? initial}) => showDatePicker(
    context: context, initialDate: initial ?? DateTime.now(), firstDate: DateTime(1950), lastDate: DateTime(2100));

String isoDate(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

double numOf(dynamic v) => double.tryParse('$v') ?? 0;

String rupees(dynamic v) => 'Rs.${numOf(v).toStringAsFixed(0)}';
