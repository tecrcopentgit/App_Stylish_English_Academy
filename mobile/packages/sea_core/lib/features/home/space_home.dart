import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_client.dart';
import '../../core/theme/app_theme.dart';
import '../../widgets/kit.dart';
import '../../widgets/space.dart';
import '../courses/course_detail.dart';

/// The student and parent home header: night sky, big title, a swipeable row of course planets.
class SpaceHero extends ConsumerStatefulWidget {
  const SpaceHero({super.key, required this.name, required this.line, required this.onBell, this.photo});

  final String name;
  final String line;
  final String? photo;
  final VoidCallback onBell;

  @override
  ConsumerState<SpaceHero> createState() => _SpaceHeroState();
}

class _SpaceHeroState extends ConsumerState<SpaceHero> {
  final _page = PageController(viewportFraction: 0.6, initialPage: 0);

  @override
  void dispose() {
    _page.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    const mine = '/enrolments/?status=active&page_size=100';
    final all = rowsOf(ref.watch(jsonProvider('/courses/?page_size=100')).valueOrNull);
    final enrolled = rowsOf(ref.watch(jsonProvider(mine)).valueOrNull).map((e) => '${e['course']}').toSet();
    final courses = [...all.where((c) => enrolled.contains('${c['id']}')), ...all.where((c) => !enrolled.contains('${c['id']}'))];
    return NightPanel(
      height: 590 + top,
      child: Padding(
        padding: EdgeInsets.only(top: top + 14),
        child: Column(children: [
          FadeSlideIn(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 22),
              child: Row(children: [
                Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Colors.white54, width: 2)),
                  child: Avatar(widget.name, photo: widget.photo, size: 40),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Hello, ${widget.name.split(' ').first}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16)),
                    Text(widget.line, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white70, fontSize: 12)),
                  ]),
                ),
                IconButton.filled(
                  style: IconButton.styleFrom(backgroundColor: Colors.white.withValues(alpha: 0.16), foregroundColor: Colors.white),
                  onPressed: widget.onBell,
                  icon: const Icon(Icons.notifications_none_rounded),
                ),
              ]),
            ),
          ),
          const SizedBox(height: 16),
          const FadeSlideIn(
            child: Align(
              alignment: Alignment.centerLeft,
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: 26),
                child: Text('Learning\nJourney', style: TextStyle(color: Colors.white, fontSize: 46, height: 1.02, fontWeight: FontWeight.w900, letterSpacing: -1.2)),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Expanded(
            child: courses.isEmpty
                ? const Center(child: Text('Your courses will appear here.', style: TextStyle(color: Colors.white70)))
                : PageView.builder(
                    controller: _page,
                    clipBehavior: Clip.none,
                    itemCount: courses.length,
                    itemBuilder: (context, i) => _Orbit(controller: _page, index: i, course: courses[i], enrolled: enrolled.contains('${courses[i]['id']}')),
                  ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 6, 24, 18),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              for (var i = 0; i < 4; i++)
                Align(widthFactor: 0.7, child: Container(padding: const EdgeInsets.all(2), decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle), child: Avatar('${['Joy', 'Ken', 'Lia', 'Sam'][i]}', size: 28, index: i))),
              const SizedBox(width: 14),
              Flexible(child: Text(courses.isEmpty ? 'Swipe to explore' : '${courses.length} courses to explore  ·  swipe', style: const TextStyle(color: Colors.white70, fontSize: 12))),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// One course: a planet above a white card with a faint number, the title, a line of text and a yellow arrow.
class _Orbit extends StatelessWidget {
  const _Orbit({required this.controller, required this.index, required this.course, required this.enrolled});

  final PageController controller;
  final int index;
  final Map<String, dynamic> course;
  final bool enrolled;

  @override
  Widget build(BuildContext context) {
    final style = PlanetStyle.forKey('${course['id']}');
    void open() => Navigator.of(context).push(PageRouteBuilder(
          transitionDuration: const Duration(milliseconds: 520),
          pageBuilder: (_, __, ___) => CourseDetailScreen(course: course, tone: Brand.tones[index % Brand.tones.length], index: index + 1, style: style),
          transitionsBuilder: (_, a, __, child) => FadeTransition(opacity: a, child: child),
        ));
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final page = controller.hasClients && controller.position.haveDimensions ? (controller.page ?? 0) : 0.0;
        final near = (1 - (index - page).abs()).clamp(0.0, 1.0).toDouble();
        final scale = 0.84 + 0.16 * near;
        return Transform.scale(
          scale: scale,
          alignment: Alignment.bottomCenter,
          child: Opacity(
            opacity: 0.55 + 0.45 * near,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 5),
              child: Stack(clipBehavior: Clip.none, alignment: Alignment.topCenter, children: [
                Positioned.fill(
                  top: 78,
                  bottom: 30,
                  child: GestureDetector(
                    onTap: open,
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(16, 78, 16, 38),
                      decoration: BoxDecoration(
                        color: Color.lerp(const Color(0xFFB9B2F5), Colors.white, near),
                        borderRadius: BorderRadius.circular(34),
                        boxShadow: [BoxShadow(color: Brand.night3.withValues(alpha: 0.35 * near), blurRadius: 24, offset: const Offset(0, 12))],
                      ),
                      child: Stack(children: [
                        Positioned(right: -6, top: -22, child: Text('${index + 1}', style: TextStyle(fontSize: 96, fontWeight: FontWeight.w900, color: Brand.ink.withValues(alpha: 0.07)))),
                        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('${course['title']}', maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Brand.ink, fontWeight: FontWeight.w900, fontSize: 19, height: 1.1)),
                          const SizedBox(height: 6),
                          Expanded(
                            child: Text(
                              '${course['description'] ?? ''}'.isEmpty ? '${course['mode'] ?? ''} course ${course['level'] == null ? '' : '· ${course['level']}'}' : '${course['description']}',
                              maxLines: 3,
                              overflow: TextOverflow.fade,
                              style: TextStyle(color: Brand.ink.withValues(alpha: 0.6), fontSize: 12.5, height: 1.35),
                            ),
                          ),
                        ]),
                      ]),
                    ),
                  ),
                ),
                Positioned(top: 0, child: Hero(tag: 'planet-${course['id']}', child: Planet(size: 138, style: style, phase: (index % 5) / 5))),
                Positioned(bottom: 0, child: _GoButton(onTap: open, done: enrolled)),
              ]),
            ),
          ),
        );
      },
    );
  }
}

/// Yellow round arrow with a white ring that gently pulses.
class _GoButton extends StatefulWidget {
  const _GoButton({required this.onTap, required this.done});

  final VoidCallback onTap;
  final bool done;

  @override
  State<_GoButton> createState() => _GoButtonState();
}

class _GoButtonState extends State<_GoButton> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        builder: (context, child) => Container(
          decoration: BoxDecoration(shape: BoxShape.circle, boxShadow: [BoxShadow(color: Brand.sun.withValues(alpha: 0.35 + 0.25 * _c.value), blurRadius: 14 + 10 * _c.value, spreadRadius: 1)]),
          child: child,
        ),
        child: Material(
          color: Brand.sun,
          shape: const CircleBorder(side: BorderSide(color: Colors.white, width: 4)),
          child: InkWell(customBorder: const CircleBorder(), onTap: widget.onTap, child: SizedBox(width: 62, height: 62, child: Icon(widget.done ? Icons.play_arrow_rounded : Icons.arrow_forward_rounded, size: 30, color: Colors.white))),
        ),
      );
}
