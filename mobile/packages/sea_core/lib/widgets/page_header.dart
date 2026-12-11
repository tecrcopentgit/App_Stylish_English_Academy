import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';
import 'kit.dart';
import 'space.dart';

/// Night-sky title block with a floating planet; the screen content sits on the light page below it.
class PageHeader extends StatelessWidget {
  const PageHeader(this.title, {super.key, this.subtitle, this.trailing});

  final String title;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: NightPanel(
        height: 128 + top * 0.4,
        child: Stack(children: [
          const Positioned(right: -14, top: -6, child: Planet(size: 104, style: PlanetStyle.earth)),
          Padding(
            padding: EdgeInsets.fromLTRB(22, 22 + top * 0.4, 22, 0),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: FadeSlideIn(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w900, letterSpacing: -0.5)),
                    if (subtitle != null) Padding(padding: const EdgeInsets.only(right: 90), child: Text(subtitle!, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.w600))),
                  ]),
                ),
              ),
              if (trailing != null) trailing!,
            ]),
          ),
        ]),
      ),
    );
  }
}
