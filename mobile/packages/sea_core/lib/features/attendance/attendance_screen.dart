import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/act.dart';
import '../../core/network/api_client.dart';
import '../../core/theme/app_theme.dart';
import '../../widgets/async_view.dart';
import '../../widgets/charts.dart';
import '../../widgets/kit.dart';
import '../../widgets/page_header.dart';
import '../authentication/auth_controller.dart';

const _states = <String, (String, Color)>{
  'present': ('Present', Color(0xFF2E9E6B)),
  'absent': ('Absent', Color(0xFFE04F5F)),
  'late': ('Late', Color(0xFFF2A33A)),
  'leave': ('Leave', Color(0xFF6B7BA8)),
};

/// Attendance tab. Staff mark the students under their care; admin also gets the academy-wide overview.
class AttendanceTab extends ConsumerWidget {
  const AttendanceTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(authProvider).valueOrNull;
    if (me != null && me.can('attendance.manage')) {
      return DefaultTabController(
        length: 2,
        child: Column(children: [
          const PageHeader('Attendance', subtitle: 'Daily presence of every student'),
          const TabBar(tabs: [Tab(text: 'Overview'), Tab(text: 'Mark')]),
          const Expanded(child: TabBarView(children: [AttendanceOverview(), MarkAttendance()])),
        ]),
      );
    }
    return const Column(children: [
      PageHeader('Attendance', subtitle: 'Mark the students under your care'),
      Expanded(child: MarkAttendance()),
    ]);
  }
}

/// Admin: totals for a day, per staff member, and the last seven days.
class AttendanceOverview extends ConsumerStatefulWidget {
  const AttendanceOverview({super.key});

  @override
  ConsumerState<AttendanceOverview> createState() => _OverviewState();
}

class _OverviewState extends ConsumerState<AttendanceOverview> {
  DateTime _day = DateTime.now();

  @override
  Widget build(BuildContext context) {
    final path = '/day-attendance/summary/?date=${isoDate(_day)}';
    return ListView(padding: const EdgeInsets.fromLTRB(20, 12, 20, 32), children: [
      _DayBar(day: _day, onChanged: (d) => setState(() => _day = d)),
      AsyncView(
        value: ref.watch(jsonProvider(path)),
        onRetry: () => ref.invalidate(jsonProvider(path)),
        builder: (d) {
          final staff = rowsOf(d['by_staff']);
          final trend = rowsOf(d['trend']);
          final marked = trend.where((t) => t['rate'] != null).toList();
          return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            GridView.count(
              crossAxisCount: 2, shrinkWrap: true, physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 12, crossAxisSpacing: 12, childAspectRatio: 1.7,
              children: [
                StatTile('Present', '${d['present']}', _states['present']!.$2),
                StatTile('Absent', '${d['absent']}', _states['absent']!.$2),
                StatTile('Late', '${d['late']}', _states['late']!.$2),
                StatTile('Not marked yet', '${d['unmarked']}', Brand.navy),
              ],
            ),
            const SectionTitle('By staff member'),
            if (staff.isEmpty) const Text('No students yet.'),
            for (final s in staff)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: SoftCard(
                  child: Row(children: [
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('${s['name']}', style: const TextStyle(fontWeight: FontWeight.w800)),
                      Text('${s['total']} students  ·  ${s['unmarked']} not marked'),
                    ])),
                    _Dot('${s['present']}', _states['present']!.$2),
                    _Dot('${s['absent']}', _states['absent']!.$2),
                    _Dot('${s['late']}', _states['late']!.$2),
                  ]),
                ),
              ),
            const SectionTitle('Attendance rate, last 7 days (%)'),
            SoftCard(
              child: marked.length < 2
                  ? const Text('Mark attendance on a few days to see the trend.')
                  : LineChartView(
                      labels: [for (final t in marked) '${t['date']}'.substring(8)],
                      values: [for (final t in marked) numOf(t['rate'])],
                      top: 100),
            ),
          ]);
        },
      ),
    ]);
  }
}

class _Dot extends StatelessWidget {
  const _Dot(this.text, this.color);

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(left: 6),
        child: CircleAvatar(radius: 15, backgroundColor: color.withValues(alpha: 0.18), child: Text(text, style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: 12))),
      );
}

class _DayBar extends StatelessWidget {
  const _DayBar({required this.day, required this.onChanged});

  final DateTime day;
  final ValueChanged<DateTime> onChanged;

  @override
  Widget build(BuildContext context) {
    final today = DateTime.now();
    final isToday = isoDate(day) == isoDate(today);
    return Row(children: [
      IconButton(icon: const Icon(Icons.chevron_left), onPressed: () => onChanged(day.subtract(const Duration(days: 1)))),
      Expanded(
        child: TextButton(
          onPressed: () async {
            final d = await pickDate(context, initial: day);
            if (d != null) onChanged(d);
          },
          child: Text(isToday ? 'Today  ·  ${isoDate(day)}' : isoDate(day), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
        ),
      ),
      IconButton(icon: const Icon(Icons.chevron_right), onPressed: isToday ? null : () => onChanged(day.add(const Duration(days: 1)))),
    ]);
  }
}

/// Pick a day, tap a status for each student, then save. Saving again the same day corrects the marks.
class MarkAttendance extends ConsumerStatefulWidget {
  const MarkAttendance({super.key});

  @override
  ConsumerState<MarkAttendance> createState() => _MarkState();
}

class _MarkState extends ConsumerState<MarkAttendance> {
  DateTime _day = DateTime.now();
  String _staff = ''; // '' everyone allowed, 'me', 'none' or a staff id
  final Map<String, String> _picked = {}; // student id -> chosen status (this edit session)
  bool _busy = false;

  String get _path => '/day-attendance/roster/?date=${isoDate(_day)}${_staff.isEmpty ? '' : '&staff=$_staff'}';

  Future<void> _save(List<Map<String, dynamic>> rows) async {
    final marks = [
      for (final r in rows)
        if (_picked.containsKey('${r['student']}')) {'student': r['student'], 'status': _picked['${r['student']}']},
    ];
    if (marks.isEmpty) return toast(context, 'Choose a status for at least one student.');
    setState(() => _busy = true);
    final reply = await act(context, ref, (d) => d.post('/day-attendance/mark/', data: {'date': isoDate(_day), 'marks': marks}));
    if (!mounted) return;
    setState(() => _busy = false);
    if (reply != null) {
      _picked.clear();
      ref.invalidate(jsonProvider(_path));
      ref.invalidate(jsonProvider('/day-attendance/summary/?date=${isoDate(_day)}'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(authProvider).valueOrNull;
    final admin = me?.can('attendance.manage') ?? false;
    final staffList = admin ? ref.watch(jsonProvider('/staff/?page_size=100')).valueOrNull : null;
    return Column(children: [
      Padding(padding: const EdgeInsets.fromLTRB(12, 8, 12, 0), child: _DayBar(day: _day, onChanged: (d) => setState(() { _day = d; _picked.clear(); }))),
      if (admin)
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
          child: DropdownButtonFormField<String>(
            initialValue: _staff,
            decoration: const InputDecoration(labelText: 'Show students of', prefixIcon: Icon(Icons.badge_outlined)),
            items: [
              const DropdownMenuItem(value: '', child: Text('Everyone')),
              const DropdownMenuItem(value: 'none', child: Text('Not assigned')),
              for (final s in rowsOf(staffList)) DropdownMenuItem(value: '${s['id']}', child: Text('${s['full_name']}')),
            ],
            onChanged: (v) => setState(() { _staff = v ?? ''; _picked.clear(); }),
          ),
        ),
      Expanded(
        child: AsyncView(
          value: ref.watch(jsonProvider(_path)),
          onRetry: () => ref.invalidate(jsonProvider(_path)),
          builder: (d) {
            final rows = rowsOf(d['rows']);
            if (rows.isEmpty) {
              return const Center(child: Padding(padding: EdgeInsets.all(24), child: Text('No students are under your care yet. Ask the admin to assign students to you, or take them from the Students tab.', textAlign: TextAlign.center)));
            }
            return Column(children: [
              Expanded(
                child: ListView.separated(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
                  itemCount: rows.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (context, i) {
                    final r = rows[i];
                    final id = '${r['student']}';
                    final current = _picked[id] ?? r['status'] as String?;
                    return SoftCard(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(children: [
                          Avatar('${r['name']}', photo: r['photo'] as String?, index: i, size: 40),
                          const SizedBox(width: 12),
                          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text('${r['name']}', style: const TextStyle(fontWeight: FontWeight.w800)),
                            Text('${r['code']}${'${r['standard'] ?? ''}'.isEmpty ? '' : '  ·  Class ${r['standard']}'}${admin && r['staff'] != null ? '  ·  ${r['staff']}' : ''}', style: const TextStyle(fontSize: 12)),
                          ])),
                        ]),
                        const SizedBox(height: 10),
                        Wrap(spacing: 8, children: [
                          for (final e in _states.entries)
                            ChoiceChip(
                              label: Text(e.value.$1, style: TextStyle(color: current == e.key ? Colors.white : null, fontWeight: FontWeight.w700)),
                              selected: current == e.key,
                              selectedColor: e.value.$2,
                              showCheckmark: false,
                              onSelected: (_) => setState(() => _picked[id] = e.key),
                            ),
                        ]),
                      ]),
                    );
                  },
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
                child: Row(children: [
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(minimumSize: const Size(0, 50)),
                    onPressed: () => setState(() { for (final r in rows) { _picked['${r['student']}'] = 'present'; } }),
                    child: const Text('All present'),
                  ),
                  const SizedBox(width: 12),
                  Expanded(child: FilledButton(onPressed: _busy ? null : () => _save(rows), child: Text(_busy ? 'Saving...' : 'Save attendance (${_picked.length})'))),
                ]),
              ),
            ]);
          },
        ),
      ),
    ]);
  }
}
