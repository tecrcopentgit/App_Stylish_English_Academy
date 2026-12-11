import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/act.dart';
import '../../widgets/kit.dart';

/// Timed quiz: start, answer, submit. The server marks it, so the answers never leave the server.
class QuizScreen extends ConsumerStatefulWidget {
  const QuizScreen({super.key, required this.quizId, required this.title});

  final String quizId;
  final String title;

  @override
  ConsumerState<QuizScreen> createState() => _QuizState();
}

class _QuizState extends ConsumerState<QuizScreen> {
  Map<String, dynamic>? _attempt;
  final Map<String, String> _answers = {};
  final Map<String, TextEditingController> _text = {};
  String? _result;
  bool _busy = false;

  @override
  void dispose() {
    for (final c in _text.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _start() async {
    setState(() => _busy = true);
    final r = await act(context, ref, (d) => d.post('/quizzes/${widget.quizId}/start/', data: {}));
    if (mounted) {
      setState(() {
        _busy = false;
        if (r != null) _attempt = Map<String, dynamic>.from(r.data as Map);
      });
    }
  }

  Future<void> _submit() async {
    setState(() => _busy = true);
    final answers = {..._answers, for (final e in _text.entries) if (e.value.text.trim().isNotEmpty) e.key: e.value.text.trim()};
    final r = await act(context, ref, (d) => d.post('/quiz-attempts/${_attempt!['attempt']}/submit/', data: {'answers': answers}));
    if (mounted) {
      setState(() {
        _busy = false;
        if (r != null) _result = 'You scored ${r.data['score']} out of ${r.data['total']}.${r.data['late'] == true ? ' Time had run out.' : ''}';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final questions = _attempt == null ? <Map<String, dynamic>>[] : List<Map<String, dynamic>>.from(_attempt!['questions'] as List);
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        if (_result != null) ...[
          SoftCard(child: Text(_result!, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18))),
          const SizedBox(height: 16),
          FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Back to course')),
        ] else if (_attempt == null) ...[
          const Text('The timer starts when you press Start. Answers are checked when you submit.'),
          const SizedBox(height: 16),
          FilledButton(onPressed: _busy ? null : _start, child: const Text('Start quiz')),
        ] else ...[
          for (var i = 0; i < questions.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: SoftCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${i + 1}. ${questions[i]['text']}', style: const TextStyle(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 8),
                  if (questions[i]['kind'] == 'short')
                    TextField(controller: _text.putIfAbsent('${questions[i]['id']}', TextEditingController.new), decoration: const InputDecoration(hintText: 'Your answer'))
                  else
                    RadioGroup<String>(
                      groupValue: _answers['${questions[i]['id']}'],
                      onChanged: (v) => setState(() => _answers['${questions[i]['id']}'] = v!),
                      child: Column(children: [
                        for (final o in List<String>.from((questions[i]['options'] as List).map((e) => '$e')))
                          RadioListTile<String>(contentPadding: EdgeInsets.zero, title: Text(o), value: o),
                      ]),
                    ),
                ]),
              ),
            ),
          FilledButton(onPressed: _busy ? null : _submit, child: const Text('Submit answers')),
        ],
      ]),
    );
  }
}
