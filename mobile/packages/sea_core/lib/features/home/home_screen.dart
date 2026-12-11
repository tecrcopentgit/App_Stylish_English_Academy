import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_client.dart';
import '../../core/theme/app_theme.dart';
import '../../widgets/async_view.dart';
import '../../widgets/kit.dart';
import '../alerts/alerts_screen.dart';
import 'space_home.dart';
import '../../widgets/space.dart';
import '../authentication/auth_controller.dart';
import '../progress/student_context.dart';

/// Greeting row: round avatar, name, a line of context and a bell for alerts.
class Greeting extends StatelessWidget {
  const Greeting({super.key, required this.name, required this.line, this.photo, this.onBell});

  final String name;
  final String line;
  final String? photo;
  final VoidCallback? onBell;

  @override
  Widget build(BuildContext context) => FadeSlideIn(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 4),
          child: Row(children: [
            Container(
              padding: const EdgeInsets.all(3),
              decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
              child: Avatar(name, photo: photo, size: 50),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Hello, ${name.split(' ').first}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 20)),
                Text(line, maxLines: 1, overflow: TextOverflow.ellipsis),
              ]),
            ),
            if (onBell != null)
              Material(
                color: Colors.white,
                shape: const CircleBorder(),
                child: InkWell(customBorder: const CircleBorder(), onTap: onBell, child: const SizedBox(width: 48, height: 48, child: Icon(Icons.notifications_none_rounded))),
              ),
          ]),
        ),
      );
}

void _openAlerts(BuildContext context) => Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => const Scaffold(body: SafeArea(top: false, child: AlertsScreen())),
    ));

/// Student and parent home: greeting, progress hero, three tiles, skills, timetable and news.
class FamilyHome extends ConsumerWidget {
  const FamilyHome({super.key});

  static const _days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authProvider).valueOrNull!;
    return ListView(padding: const EdgeInsets.only(bottom: 24), children: [
      WithStudent(
        shrink: true,
        builder: (id, name) => _Summary(id: id, name: name, parent: user.role == 'parent'),
      ),
      const SectionTitle('Timetable'),
      TimetableStrip(days: _days),
      const SectionTitle('News'),
      const NewsList(),
    ]);
  }
}

class _Summary extends ConsumerWidget {
  const _Summary({required this.id, required this.name, required this.parent});

  final String id;
  final String name;
  final bool parent;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final path = '/analytics/student/$id/';
    return AsyncView(
      value: ref.watch(jsonProvider(path)),
      onRetry: () => ref.invalidate(jsonProvider(path)),
      builder: (d) {
        final overall = d['combined_percent'] ?? d['overall_percent'];
        final skills = List<Map<String, dynamic>>.from((d['skills'] as List?) ?? const []);
        String pct(dynamic v) => v == null ? '—' : '$v%';
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SpaceHero(name: name, line: overall == null ? (parent ? 'Your child at a glance' : 'Your learning at a glance') : 'Progress: $overall%', onBell: () => _openAlerts(context)),
          const SizedBox(height: 4),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
            child: SizedBox(
              height: 132,
              child: Row(children: [
                Expanded(child: StatTile('Present', pct(d['attendance_percent']), Brand.teal, icon: Icons.event_available_rounded)),
                const SizedBox(width: 12),
                Expanded(child: StatTile('Homework', pct(d['homework_percent']), Brand.coral, icon: Icons.edit_note_rounded)),
                const SizedBox(width: 12),
                Expanded(child: StatTile('Score', pct(overall), Brand.orange, icon: Icons.stars_rounded)),
              ]),
            ),
          ),
          if (skills.isNotEmpty) ...[
            const SectionTitle('Skills'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: SoftCard(
                child: Column(children: [
                  for (var i = 0; i < skills.length && i < 4; i++) SkillBar(skills[i]['skill'] as String, numOf(skills[i]['latest']), Brand.tones[i % Brand.tones.length]),
                ]),
              ),
            ),
          ],
        ]);
      },
    );
  }
}

class TimetableStrip extends ConsumerWidget {
  const TimetableStrip({super.key, required this.days});

  final List<String> days;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    const path = '/timetable/?page_size=50';
    return SizedBox(
      height: 112,
      child: AsyncView(
        value: ref.watch(jsonProvider(path)),
        onRetry: () => ref.invalidate(jsonProvider(path)),
        builder: (data) {
          final rows = rowsOf(data);
          if (rows.isEmpty) return const Padding(padding: EdgeInsets.symmetric(horizontal: 20), child: Text('No timetable yet.'));
          return ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            itemCount: rows.length,
            separatorBuilder: (_, __) => const SizedBox(width: 12),
            itemBuilder: (context, i) {
              final r = rows[i];
              final tone = Brand.tones[i % Brand.tones.length];
              final fg = Brand.onTone(tone);
              String hm(dynamic t) => '$t'.substring(0, 5);
              return Container(
                width: 170,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: tone, borderRadius: BorderRadius.circular(30)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.end, children: [
                  Text(days[(r['weekday'] as int).clamp(0, 6)], style: TextStyle(color: fg, fontWeight: FontWeight.w800, fontSize: 20)),
                  Text('${hm(r['starts_at'])} – ${hm(r['ends_at'])}', style: TextStyle(color: fg)),
                  Text('${r['batch_label']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: fg, fontSize: 12)),
                ]),
              );
            },
          );
        },
      ),
    );
  }
}

class NewsList extends ConsumerWidget {
  const NewsList({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    const path = '/announcements/?page_size=3';
    return AsyncView(
      value: ref.watch(jsonProvider(path)),
      onRetry: () => ref.invalidate(jsonProvider(path)),
      builder: (data) {
        final rows = rowsOf(data);
        if (rows.isEmpty) return const Padding(padding: EdgeInsets.symmetric(horizontal: 20), child: Text('No announcements.'));
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Column(children: [
            for (final r in rows)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: SizedBox(
                  width: double.infinity,
                  child: SoftCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${r['title']}', style: const TextStyle(fontWeight: FontWeight.w800)),
                    Text('${r['body']}'),
                  ])),
                ),
              ),
          ]),
        );
      },
    );
  }
}

/// Home for trainers, counsellors and the rest of the team.
class StaffHome extends ConsumerWidget {
  const StaffHome({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authProvider).valueOrNull!;
    const students = '/students/?page_size=1';
    final count = ref.watch(jsonProvider(students)).valueOrNull;
    final total = count is Map ? count['count'] : null;
    final canSee = user.can('students.view_all') || user.can('students.view_assigned') || user.can('students.view_basic') || user.can('attendance.mark');
    return ListView(padding: const EdgeInsets.only(bottom: 24), children: [
      NightPanel(
        height: 330 + MediaQuery.paddingOf(context).top,
        child: Stack(children: [
          const Positioned(right: -36, bottom: 6, child: Planet(size: 190, style: PlanetStyle.earth)),
          const Positioned(right: 130, bottom: 150, child: Rocket(size: 38)),
          Padding(
            padding: EdgeInsets.fromLTRB(22, MediaQuery.paddingOf(context).top + 14, 22, 22),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Container(padding: const EdgeInsets.all(3), decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Colors.white54, width: 2)), child: Avatar(user.name, size: 40)),
                const SizedBox(width: 12),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Hello, ${user.name.split(' ').first}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16)),
                  Text(user.roleName ?? 'Your day at a glance', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white70, fontSize: 12)),
                ])),
                IconButton.filled(style: IconButton.styleFrom(backgroundColor: Colors.white.withValues(alpha: 0.16), foregroundColor: Colors.white), onPressed: () => _openAlerts(context), icon: const Icon(Icons.notifications_none_rounded)),
              ]),
              const Spacer(),
              const Text('Students in\nyour care', style: TextStyle(color: Colors.white, fontSize: 34, height: 1.05, fontWeight: FontWeight.w900, letterSpacing: -0.8)),
              const SizedBox(height: 6),
              CountUp(total == null || !canSee ? '—' : '$total', style: const TextStyle(fontSize: 64, fontWeight: FontWeight.w900, letterSpacing: -2, color: Brand.sun)),
            ]),
          ),
        ]),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
        child: SizedBox(
          height: 120,
          child: Row(children: [
            Expanded(child: StatTile('Today', FamilyHome._days[DateTime.now().weekday - 1], Brand.coral, icon: Icons.today_rounded)),
            const SizedBox(width: 12),
            Expanded(child: StatTile('Role', user.roleName ?? 'Staff', Brand.lavender, icon: Icons.badge_rounded)),
          ]),
        ),
      ),
      const SectionTitle('Timetable'),
      TimetableStrip(days: FamilyHome._days),
      const SectionTitle('News'),
      const NewsList(),
    ]);
  }
}
