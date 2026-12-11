import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';

/// Dark floating pill with one round highlighted button for the current tab, as in the reference design.
class FloatingNav extends StatelessWidget {
  const FloatingNav({super.key, required this.items, required this.index, required this.onTap});

  final List<(IconData, String)> items;
  final int index;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
          child: Container(
            height: 68,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(
              color: Brand.ink,
              borderRadius: BorderRadius.circular(34),
              boxShadow: [BoxShadow(color: Brand.night3.withValues(alpha: 0.45), blurRadius: 22, offset: const Offset(0, 8))],
            ),
            child: Row(children: [
              for (var i = 0; i < items.length; i++)
                Expanded(
                  child: Tooltip(
                    message: items[i].$2,
                    child: Semantics(
                      button: true,
                      selected: i == index,
                      label: items[i].$2,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => onTap(i),
                        child: Center(child: _Dot(icon: items[i].$1, selected: i == index)),
                      ),
                    ),
                  ),
                ),
            ]),
          ),
        ),
      );
}

class _Dot extends StatelessWidget {
  const _Dot({required this.icon, required this.selected});

  final IconData icon;
  final bool selected;

  @override
  Widget build(BuildContext context) => AnimatedContainer(
        duration: const Duration(milliseconds: 380),
        curve: Curves.easeOutBack,
        width: selected ? 50 : 38,
        height: selected ? 50 : 38,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: selected ? Brand.sun : Colors.transparent,
          border: Border.all(color: selected ? Colors.white.withValues(alpha: 0.9) : Colors.transparent, width: 2.5),
        ),
        child: TweenAnimationBuilder<Color?>(
          tween: ColorTween(end: selected ? Brand.ink : Colors.white70),
          duration: const Duration(milliseconds: 300),
          builder: (context, c, _) => Icon(icon, size: selected ? 24 : 22, color: c),
        ),
      );
}
