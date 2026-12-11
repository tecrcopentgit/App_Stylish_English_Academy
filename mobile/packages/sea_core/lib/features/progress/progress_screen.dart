import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_client.dart';
import '../../core/theme/app_theme.dart';
import '../../widgets/async_view.dart';
import '../../widgets/charts.dart';
import '../../widgets/kit.dart';
import '../../widgets/page_header.dart';
import '../performance/results.dart';
import 'student_context.dart';

String _short(String t) => t.length <= 5 ? t : t.substring(0, 5);

String _fmt(dynamic v, [String suffix = '']) => v == null ? '—' : '$v$suffix';

class ProgressScreen extends StatelessWidget {
  const ProgressScreen({super.key});

  @override
  Widget build(BuildContext context) => Column(children: [
        const PageHeader('Progress', subtitle: 'Skills, attendance and next steps'),
        Expanded(child: WithStudent(builder: (id, name) => _Progress(id: id, name: name))),
      ]);
}

class _Progress extends ConsumerWidget {
  const _Progress({required this.id, required this.name});

  final String id;
  final String name;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final path = '/analytics/student/$id/';
    return AsyncView(
      value: ref.watch(jsonProvider(path)),
      onRetry: () => ref.invalidate(jsonProvider(path)),
      builder: (d) {
        final skills = List<Map<String, dynamic>>.from(d['skills'] as List);
        final tips = List<String>.from(d['recommendations'] as List);
        return ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 24), children: [
          HeroCard(
            color: Brand.sand,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(color: Brand.ink, borderRadius: BorderRadius.circular(16)),
                  child: const Icon(Icons.bar_chart_rounded, color: Colors.white),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(color: Brand.ink, borderRadius: BorderRadius.circular(20)),
                  child: Text('${d['category']}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
                ),
              ]),
              const SizedBox(height: 14),
              Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                CountUp(_fmt(d['combined_percent'] ?? d['overall_percent'], '%'), style: const TextStyle(fontSize: 46, fontWeight: FontWeight.w900, letterSpacing: -1.5)),
                const SizedBox(width: 8),
                const Padding(padding: EdgeInsets.only(bottom: 8), child: Text('average score', style: TextStyle(fontWeight: FontWeight.w700))),
              ]),
              const SizedBox(height: 10),
              BarChartView(
                labels: [for (final k in skills) _short('${k['skill']}')],
                values: [for (final k in skills) numOf(k['latest'])],
                color: Brand.orange,
                height: 150,
              ),
            ]),
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 124,
            child: Row(children: [
              Expanded(child: StatTile('Present', _fmt(d['attendance_percent'], '%'), Brand.teal, icon: Icons.event_available_rounded)),
              const SizedBox(width: 12),
              Expanded(child: StatTile('Homework', _fmt(d['homework_percent'], '%'), Brand.coral, icon: Icons.edit_note_rounded)),
            ]),
          ),
          const SectionTitle('Skills'),
          SoftCard(
            child: skills.isEmpty
                ? const Text('No assessment results yet.')
                : Column(children: [
                    for (var i = 0; i < skills.length; i++)
                      SkillBar(skills[i]['skill'] as String, (skills[i]['latest'] as num).toDouble(), Brand.tones[i % Brand.tones.length]),
                  ]),
          ),
          if (skills.isNotEmpty) ...[
            const SizedBox(height: 12),
            SoftCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Strong: ${(d['strengths'] as List).isEmpty ? '—' : (d['strengths'] as List).join(', ')}', style: const TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                Text('Needs practice: ${(d['needs_practice'] as List).isEmpty ? '—' : (d['needs_practice'] as List).join(', ')}'),
                const SizedBox(height: 6),
                Text('Trend: ${_fmt(d['trend'])}  ·  Consistency: ${_fmt(d['consistency'])}'),
              ]),
            ),
          ],
          const SectionTitle('Tests, school results and talents'),
          ResultKinds(List<Map<String, dynamic>>.from((d['performance'] as List?) ?? const [])),
          if (tips.isNotEmpty) ...[
            const SectionTitle('Suggested practice'),
            for (final t in tips) Padding(padding: const EdgeInsets.only(bottom: 10), child: SoftCard(child: Text(t))),
          ],
          const SizedBox(height: 8),
          Text(d['criteria'] as String, style: const TextStyle(fontSize: 11)),
        ]);
      },
    );
  }
}
