import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_kind.dart';
import '../../core/config/app_config.dart';
import '../../core/theme/app_theme.dart';
import '../../widgets/space.dart';

/// Opening screen: the logo bounces in, the app name and a line about its job fade up.
class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});

  @override
  ConsumerState<SplashScreen> createState() => _SplashState();
}

class _SplashState extends ConsumerState<SplashScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600))..forward();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final kind = ref.watch(appKindProvider);
    final pop = CurvedAnimation(parent: _c, curve: const Interval(0, 0.6, curve: Curves.elasticOut));
    final text = CurvedAnimation(parent: _c, curve: const Interval(0.5, 1, curve: Curves.easeOutCubic));
    return Scaffold(
      backgroundColor: Brand.night3,
      body: Stack(children: [
        const Positioned.fill(child: SpaceBackdrop()),
        const Positioned(right: -40, top: 90, child: Planet(size: 190, style: PlanetStyle.earth)),
        const Positioned(left: 60, bottom: 120, child: Rocket(size: 44)),
        Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ScaleTransition(
            scale: pop,
            child: Container(
              padding: const EdgeInsets.all(18),
              decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
              child: Image.asset('assets/brand/mark.png', package: 'sea_core', height: 110, errorBuilder: (_, __, ___) => Icon(kind.icon, size: 80, color: kind.accent)),
            ),
          ),
          const SizedBox(height: 26),
          FadeTransition(
            opacity: text,
            child: SlideTransition(
              position: Tween(begin: const Offset(0, 0.4), end: Offset.zero).animate(text),
              child: Column(children: [
                Text(AppConfig.brand.toUpperCase(), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, letterSpacing: 1.5, fontSize: 15)),
                const SizedBox(height: 6),
                Text('${kind.label} app', style: const TextStyle(color: Brand.sun, fontWeight: FontWeight.w800, fontSize: 28)),
                const SizedBox(height: 4),
                Text(kind.tagline, style: const TextStyle(color: Colors.white70)),
                const SizedBox(height: 28),
                const SizedBox(width: 26, height: 26, child: CircularProgressIndicator(strokeWidth: 3, color: Colors.white)),
              ]),
            ),
          ),
        ]),
      ),
      ]),
    );
  }
}
