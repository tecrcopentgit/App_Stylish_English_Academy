import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/act.dart';
import '../../core/network/api_client.dart';
import '../../core/theme/app_theme.dart';
import '../../widgets/kit.dart';
import '../../widgets/space.dart';
import 'lesson_screen.dart';
import 'quiz_screen.dart';

/// Udemy and GUVI style course page: overview, what you will learn, curriculum with progress, quizzes.
class CourseDetailScreen extends ConsumerWidget {
  const CourseDetailScreen({super.key, required this.course, required this.tone, this.index = 0, this.style});

  final Map<String, dynamic> course;
  final Color tone;
  final int index; // shown as the big faint number; 0 hides it
  final PlanetStyle? style;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final outline = '/courses/${course['id']}/outline/';
    final goals = '${course['objectives'] ?? ''}'.split('\n').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
    final value = ref.watch(jsonProvider(outline));
    final open = value.valueOrNull;
    final lessons = open == null ? <Map<String, dynamic>>[] : [for (final m in (open['modules'] as List)) ...List<Map<String, dynamic>>.from(m['lessons'] as List)];
    final done = lessons.where((l) => l['completed'] == true).length;
    final percent = lessons.isEmpty ? 0.0 : done * 100 / lessons.length;
    final firstVideo = lessons.cast<Map<String, dynamic>?>().firstWhere((l) => l!['has_video'] == true, orElse: () => null);
    final planet = style ?? PlanetStyle.forKey('${course['id']}');
    return Scaffold(
      backgroundColor: Brand.night3,
      body: Stack(children: [
        const Positioned.fill(child: SpaceBackdrop()),
        SafeArea(
          bottom: false,
          child: Column(children: [
            Align(alignment: Alignment.centerLeft, child: Padding(padding: const EdgeInsets.fromLTRB(8, 4, 8, 0), child: IconButton(color: Colors.white, onPressed: () => Navigator.of(context).maybePop(), icon: const Icon(Icons.arrow_back_rounded)))),
            Expanded(
              child: Stack(clipBehavior: Clip.none, children: [
                Positioned.fill(
                  top: 96,
                  child: Container(
                    decoration: const BoxDecoration(color: Colors.white, borderRadius: BorderRadius.vertical(top: Radius.circular(40))),
                    child: ClipRRect(
                      borderRadius: const BorderRadius.vertical(top: Radius.circular(40)),
                      child: ListView(padding: const EdgeInsets.fromLTRB(0, 96, 0, 40), children: [
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 24),
                          child: FadeSlideIn(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Stack(children: [
                                if (index > 0) Positioned(left: -6, top: -52, child: Text('$index', style: TextStyle(fontSize: 150, fontWeight: FontWeight.w900, color: Brand.ink.withValues(alpha: 0.06)))),
                                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  const SizedBox(height: 20),
                                  Text('${course['title']}', style: const TextStyle(color: Brand.night3, fontSize: 32, fontWeight: FontWeight.w900, height: 1.05)),
                                ]),
                              ]),
                              const SizedBox(height: 12),
                              if ('${course['description'] ?? ''}'.isNotEmpty) Text('${course['description']}', style: TextStyle(color: Brand.ink.withValues(alpha: 0.65), height: 1.45)),
                              const SizedBox(height: 14),
                              Wrap(spacing: 8, runSpacing: 6, children: [
                                Chip(label: Text('${course['mode']}')),
                                if ('${course['level'] ?? ''}'.isNotEmpty) Chip(label: Text('${course['level']}')),
                                if (course['duration_weeks'] != null) Chip(label: Text('${course['duration_weeks']} weeks')),
                                Chip(label: Text(numOf(course['price']) == 0 ? 'Free' : rupees(course['price']))),
                              ]),
                            ]),
                          ),
                        ),
                        if (firstVideo != null)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(24, 18, 24, 0),
                            child: FadeSlideIn(
                              child: GestureDetector(
                                onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => LessonScreen(lesson: firstVideo))),
                                child: Container(
                                  height: 150,
                                  clipBehavior: Clip.antiAlias,
                                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(30), boxShadow: [BoxShadow(color: Brand.night3.withValues(alpha: 0.3), blurRadius: 20, offset: const Offset(0, 10))]),
                                  child: Stack(fit: StackFit.expand, children: [
                                    const SpaceBackdrop(rings: false),
                                    Positioned(right: -20, bottom: -40, child: Planet(size: 150, style: planet, float: false)),
                                    Center(child: Container(width: 64, height: 64, decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.45), shape: BoxShape.circle, border: Border.all(color: Colors.white54, width: 2)), child: const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 38))),
                                    Positioned(left: 18, bottom: 14, child: Text('Start: ${firstVideo['title']}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800))),
                                  ]),
                                ),
                              ),
                            ),
                          ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            if (open != null) ...[
                              SkillBar('Your progress', percent, Brand.blue),
                              Text('$done of ${lessons.length} lessons done'),
                            ] else if (course['mode'] != 'offline') ...[
                              FilledButton(
                                onPressed: () async {
                                  final r = await act(context, ref, (d) => d.post('/courses/${course['id']}/enrol/', data: {}));
                                  if (r != null) ref.invalidate(jsonProvider(outline));
                                },
                                child: Text(numOf(course['price']) == 0 ? 'Enrol for free' : 'Enrol'),
                              ),
                            ] else
                              const Text('This is a classroom course. Contact the academy to join.'),
                            if (goals.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              const SectionTitle('What you will learn'),
                              SoftCard(child: Column(children: [for (final g in goals) Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [const Icon(Icons.check_circle, size: 18, color: Brand.teal), const SizedBox(width: 10), Expanded(child: Text(g))]))])),
                            ],
                          ]),
                        ),
                        const SizedBox(height: 16),
                        if (open != null) _Curriculum(outline: open, onChanged: () => ref.invalidate(jsonProvider(outline)), tone: tone),
                      ]),
                    ),
                  ),
                ),
                Positioned(top: 0, right: -34, child: Hero(tag: 'planet-${course['id']}', child: Planet(size: 190, style: planet))),
                const Positioned(top: 118, right: 128, child: Rocket(size: 46)),
              ]),
            ),
          ]),
        ),
      ]),
    );
  }
}

class _Curriculum extends StatelessWidget {
  const _Curriculum({required this.outline, required this.onChanged, required this.tone});

  final dynamic outline;
  final VoidCallback onChanged;
  final Color tone;

  @override
  Widget build(BuildContext context) {
    final modules = List<Map<String, dynamic>>.from(outline['modules'] as List);
    final quizzes = List<Map<String, dynamic>>.from(outline['quizzes'] as List);
    final tasks = List<Map<String, dynamic>>.from(outline['assignments'] as List);
    var number = 0;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Curriculum', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 20)),
        const SizedBox(height: 10),
        if (modules.isEmpty) const Text('Lessons will appear here soon.'),
        for (var m = 0; m < modules.length; m++)
          Card(
            child: ExpansionTile(
              initiallyExpanded: m == 0,
              shape: const Border(),
              title: Text('Section ${m + 1}: ${modules[m]['title']}', style: const TextStyle(fontWeight: FontWeight.w800)),
              subtitle: Text('${(modules[m]['lessons'] as List).where((l) => l['completed'] == true).length} / ${(modules[m]['lessons'] as List).length} done'),
              children: [
                for (final l in List<Map<String, dynamic>>.from(modules[m]['lessons'] as List))
                  ListTile(
                    leading: Icon(l['completed'] == true ? Icons.check_circle : (l['has_video'] == true ? Icons.play_circle_outline : Icons.article_outlined), color: l['completed'] == true ? Brand.blue : null),
                    title: Text('${++number}. ${l['title']}'),
                    subtitle: Text(l['has_video'] == true ? 'Video' : 'Reading'),
                    onTap: () async {
                      await Navigator.of(context).push(MaterialPageRoute(builder: (_) => LessonScreen(lesson: l)));
                      onChanged();
                    },
                  ),
              ],
            ),
          ),
        if (quizzes.isNotEmpty) ...[
          const SizedBox(height: 16),
          const Text('Quizzes', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 20)),
          for (final q in quizzes)
            Card(child: ListTile(leading: const Icon(Icons.quiz_outlined), title: Text('${q['title']}'), subtitle: Text('${q['minutes']} minutes'), trailing: const Icon(Icons.chevron_right), onTap: () async {
              await Navigator.of(context).push(MaterialPageRoute(builder: (_) => QuizScreen(quizId: '${q['id']}', title: '${q['title']}')));
              onChanged();
            })),
        ],
        if (tasks.isNotEmpty) ...[
          const SizedBox(height: 16),
          const Text('Assignments', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 20)),
          for (final t in tasks) Card(child: ListTile(leading: const Icon(Icons.assignment_outlined), title: Text('${t['title']}'), subtitle: Text('Due ${t['due_date']}  ·  submit on the web app'))),
        ],
        const SizedBox(height: 14),
        const Text('A certificate is issued when every lesson is done and the quizzes are passed.', style: TextStyle(fontSize: 12)),
      ]),
    );
  }
}
