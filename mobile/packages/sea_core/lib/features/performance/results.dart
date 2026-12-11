import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/act.dart';
import '../../core/network/api_client.dart';
import '../../core/theme/app_theme.dart';
import '../../widgets/async_view.dart';
import '../../widgets/kit.dart';

const _kinds = <String, String>{
  'test': 'Test',
  'school_exam': 'School exam',
  'talent': 'Talent',
  'skill': 'Skill',
  'other': 'Other',
};

/// Tests, school exam results, talent and skill scores grouped by kind. Shown to staff, admin, students and parents.
class ResultKinds extends StatelessWidget {
  const ResultKinds(this.kinds, {super.key});

  final List<Map<String, dynamic>> kinds;

  @override
  Widget build(BuildContext context) {
    if (kinds.isEmpty) {
      return const SizedBox(width: double.infinity, child: SoftCard(child: Text('No tests, school results, talents or skill scores recorded yet.')));
    }
    return Column(children: [
      for (var i = 0; i < kinds.length; i++)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: SizedBox(
            width: double.infinity,
            child: SoftCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(child: Text('${kinds[i]['label']}', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17))),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    decoration: BoxDecoration(color: Brand.tones[i % Brand.tones.length], borderRadius: BorderRadius.circular(20)),
                    child: Text('${numOf(kinds[i]['average']).toStringAsFixed(0)}%', style: TextStyle(color: Brand.onTone(Brand.tones[i % Brand.tones.length]), fontWeight: FontWeight.w900)),
                  ),
                ]),
                Text('${kinds[i]['count']} recorded${kinds[i]['trend'] == null ? '' : '  ·  ${kinds[i]['trend']}'}'),
                const SizedBox(height: 6),
                for (final s in List<Map<String, dynamic>>.from(kinds[i]['subjects'] as List))
                  SkillBar('${s['name']}', numOf(s['average']), Brand.tones[i % Brand.tones.length]),
                const Divider(height: 22),
                for (final r in List<Map<String, dynamic>>.from(kinds[i]['recent'] as List).take(3))
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(children: [
                      Expanded(child: Text('${r['title']}${'${r['subject']}'.isEmpty ? '' : '  ·  ${r['subject']}'}', maxLines: 1, overflow: TextOverflow.ellipsis)),
                      Text('${_n(r['score'])}/${_n(r['max_score'])}', style: const TextStyle(fontWeight: FontWeight.w800)),
                      const SizedBox(width: 10),
                      Text('${r['date']}'.substring(5), style: const TextStyle(fontSize: 12)),
                    ]),
                  ),
              ]),
            ),
          ),
        ),
    ]);
  }
}

String _n(dynamic v) {
  final x = numOf(v);
  return x == x.roundToDouble() ? x.toStringAsFixed(0) : x.toStringAsFixed(1);
}

/// Results of one student with an "Add result" button for staff who may record them.
class ResultsPanel extends ConsumerWidget {
  const ResultsPanel({super.key, required this.studentId, required this.canRecord});

  final String studentId;
  final bool canRecord;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final path = '/analytics/student/$studentId/';
    return Column(children: [
      if (canRecord)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: FilledButton.icon(
            icon: const Icon(Icons.add),
            label: const Text('Add a result'),
            onPressed: () async {
              if (await addResult(context, ref, studentId) == true) ref.invalidate(jsonProvider(path));
            },
          ),
        ),
      AsyncView(
        value: ref.watch(jsonProvider(path)),
        onRetry: () => ref.invalidate(jsonProvider(path)),
        builder: (d) => ResultKinds(List<Map<String, dynamic>>.from((d['performance'] as List?) ?? const [])),
      ),
    ]);
  }
}

/// Form for one result. Returns true when it was saved.
Future<bool?> addResult(BuildContext context, WidgetRef ref, String studentId) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheet) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(sheet).viewInsets.bottom),
      child: _AddResult(studentId: studentId, parent: context, ref: ref),
    ),
  );
}

class _AddResult extends StatefulWidget {
  const _AddResult({required this.studentId, required this.parent, required this.ref});

  final String studentId;
  final BuildContext parent;
  final WidgetRef ref;

  @override
  State<_AddResult> createState() => _AddResultState();
}

class _AddResultState extends State<_AddResult> {
  String _kind = 'test';
  DateTime _date = DateTime.now();
  final _subject = TextEditingController();
  final _title = TextEditingController();
  final _score = TextEditingController();
  final _max = TextEditingController(text: '100');
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_subject, _title, _score, _max]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (_title.text.trim().isEmpty || _score.text.trim().isEmpty) return toast(context, 'Add a title and the marks.');
    setState(() => _busy = true);
    final reply = await act(widget.parent, widget.ref, (d) => d.post('/performance/', data: {
          'student': widget.studentId,
          'kind': _kind,
          'subject': _subject.text.trim(),
          'title': _title.text.trim(),
          'score': _score.text.trim(),
          'max_score': _max.text.trim().isEmpty ? '100' : _max.text.trim(),
          'date': isoDate(_date),
        }));
    if (!mounted) return;
    setState(() => _busy = false);
    if (reply != null) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Add a result', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 20)),
          const SizedBox(height: 14),
          DropdownButtonFormField<String>(
            initialValue: _kind,
            decoration: const InputDecoration(labelText: 'What is it?', prefixIcon: Icon(Icons.category_outlined)),
            items: [for (final e in _kinds.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
            onChanged: (v) => setState(() => _kind = v ?? 'test'),
          ),
          const SizedBox(height: 14),
          inputField(_subject, 'Subject, talent or skill (Maths, Singing...)', icon: Icons.menu_book_outlined),
          const SizedBox(height: 14),
          inputField(_title, 'Title (Term 1 exam, Unit test 3...)', icon: Icons.title),
          const SizedBox(height: 14),
          Row(children: [
            Expanded(child: inputField(_score, 'Marks', type: const TextInputType.numberWithOptions(decimal: true))),
            const SizedBox(width: 12),
            Expanded(child: inputField(_max, 'Out of', type: const TextInputType.numberWithOptions(decimal: true))),
          ]),
          const SizedBox(height: 14),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52), shape: const StadiumBorder()),
            icon: const Icon(Icons.event),
            label: Text('Date: ${isoDate(_date)}'),
            onPressed: () async {
              final d = await pickDate(context, initial: _date);
              if (d != null) setState(() => _date = d);
            },
          ),
          const SizedBox(height: 18),
          FilledButton(onPressed: _busy ? null : _save, child: Text(_busy ? 'Saving...' : 'Save result')),
        ]),
      );
}
