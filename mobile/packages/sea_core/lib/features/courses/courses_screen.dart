import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_client.dart';
import '../../core/theme/app_theme.dart';
import '../../widgets/async_view.dart';
import '../../widgets/kit.dart';
import '../../widgets/page_header.dart';
import 'course_detail.dart';

/// Student course catalogue: "Continue learning" first, then everything else to explore.
class CoursesScreen extends ConsumerStatefulWidget {
  const CoursesScreen({super.key});

  @override
  ConsumerState<CoursesScreen> createState() => _CoursesState();
}

class _CoursesState extends ConsumerState<CoursesScreen> {
  int _filter = 0;
  static const _filters = ['All', 'Online', 'Hybrid', 'Beginner', 'Intermediate', 'Advanced'];

  bool _match(Map<String, dynamic> c) {
    switch (_filter) {
      case 1:
        return c['mode'] == 'online';
      case 2:
        return c['mode'] == 'hybrid';
      case 3:
      case 4:
      case 5:
        return c['level'] == _filters[_filter].toLowerCase();
      default:
        return true;
    }
  }

  @override
  Widget build(BuildContext context) {
    const path = '/courses/?page_size=100';
    const mine = '/enrolments/?status=active&page_size=100';
    return Column(children: [
      const PageHeader('My courses', subtitle: 'Learn at your own pace'),
      ChipRow(labels: _filters, selected: _filter, onSelected: (i) => setState(() => _filter = i)),
      const SizedBox(height: 8),
      Expanded(
        child: AsyncView(
          value: ref.watch(jsonProvider(path)),
          onRetry: () => ref.invalidate(jsonProvider(path)),
          builder: (data) {
            final all = rowsOf(data);
            final enrolled = ref.watch(jsonProvider(mine)).valueOrNull;
            final ids = enrolled == null ? <String>{} : rowsOf(enrolled).map((e) => '${e['course']}').toSet();
            final shown = all.where(_match).toList();
            final continuing = shown.where((c) => ids.contains('${c['id']}')).toList();
            final explore = shown.where((c) => !ids.contains('${c['id']}')).toList();
            if (shown.isEmpty) return const Center(child: Text('No courses match.'));
            Widget cards(List<Map<String, dynamic>> rows, {required bool mineList}) => Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Column(children: [
                    for (var i = 0; i < rows.length; i++)
                      Padding(padding: const EdgeInsets.only(bottom: 14), child: _CourseTile(course: rows[i], tone: _cardTones[(i + (mineList ? 0 : 2)) % _cardTones.length], enrolled: mineList)),
                  ]),
                );
            return ListView(padding: const EdgeInsets.only(bottom: 24), children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
                child: Row(children: [
                  _Pill(icon: Icons.library_books_rounded, text: '${all.length} courses', dark: true),
                  const SizedBox(width: 10),
                  _Pill(icon: Icons.check_circle_rounded, text: '${continuing.length} enrolled', dark: false),
                ]),
              ),
              if (continuing.isNotEmpty) ...[const SectionTitle('Continue learning'), cards(continuing, mineList: true)],
              if (explore.isNotEmpty) ...[const SectionTitle('Explore courses'), cards(explore, mineList: false)],
            ]);
          },
        ),
      ),
    ]);
  }
}

const _cardTones = [Brand.ink, Brand.lavender, Brand.coral, Brand.teal, Brand.sun, Brand.orange];

class _Pill extends StatelessWidget {
  const _Pill({required this.icon, required this.text, required this.dark});

  final IconData icon;
  final String text;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final fg = dark ? Colors.white : Brand.ink;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(color: dark ? Brand.ink : Colors.white, borderRadius: BorderRadius.circular(30)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 18, color: fg),
        const SizedBox(width: 8),
        Text(text, style: TextStyle(color: fg, fontWeight: FontWeight.w800)),
      ]),
    );
  }
}

/// Wide course card with a small caption, a bold title and a round arrow, like the reference.
class _CourseTile extends StatelessWidget {
  const _CourseTile({required this.course, required this.tone, required this.enrolled});

  final Map<String, dynamic> course;
  final Color tone;
  final bool enrolled;

  @override
  Widget build(BuildContext context) {
    final fg = Brand.onTone(tone);
    final price = numOf(course['price']);
    final caption = '${course['mode'] ?? ''}'.toUpperCase();
    void open() => Navigator.of(context).push(MaterialPageRoute(builder: (_) => CourseDetailScreen(course: course, tone: tone)));
    return HeroCard(
      color: tone,
      onTap: open,
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Text(caption, style: TextStyle(color: fg.withValues(alpha: 0.7), fontWeight: FontWeight.w800, fontSize: 11, letterSpacing: 1)),
              if (enrolled) ...[const SizedBox(width: 8), Icon(Icons.check_circle, size: 16, color: fg)],
            ]),
            const SizedBox(height: 8),
            Text('${course['title']}', maxLines: 3, overflow: TextOverflow.ellipsis, style: TextStyle(color: fg, fontWeight: FontWeight.w900, fontSize: 21, height: 1.15)),
            const SizedBox(height: 10),
            Text('${course['level'] ?? ''}${'${course['level'] ?? ''}'.isEmpty ? '' : '  ·  '}${price == 0 ? 'Free' : rupees(price)}', style: TextStyle(color: fg.withValues(alpha: 0.85), fontWeight: FontWeight.w700)),
          ]),
        ),
        const SizedBox(width: 12),
        ArrowButton(light: tone == Brand.ink ? false : true, onTap: open, size: 56),
      ]),
    );
  }
}
