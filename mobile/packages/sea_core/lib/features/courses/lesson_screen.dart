import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/network/act.dart';
import '../../widgets/kit.dart';

/// One lesson: reading, video (opens the secure player) and a done button.
class LessonScreen extends ConsumerStatefulWidget {
  const LessonScreen({super.key, required this.lesson});

  final Map<String, dynamic> lesson;

  @override
  ConsumerState<LessonScreen> createState() => _LessonState();
}

class _LessonState extends ConsumerState<LessonScreen> {
  late bool _done = widget.lesson['completed'] == true;
  bool _busy = false;

  Future<void> _watch() async {
    final r = await act(context, ref, (d) => d.get('/lessons/${widget.lesson['id']}/playback/'));
    final url = r?.data['url'] as String?;
    if (url != null) await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  }

  Future<void> _complete() async {
    setState(() => _busy = true);
    final r = await act(context, ref, (d) => d.post('/lessons/${widget.lesson['id']}/progress/', data: {'completed': true}), done: 'Lesson marked as done.');
    if (mounted) {
      setState(() {
        _busy = false;
        if (r != null) _done = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = widget.lesson;
    return Scaffold(
      appBar: AppBar(title: Text('${l['title']}')),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        if (l['has_video'] == true)
          SoftCard(
            onTap: _watch,
            child: const Row(children: [Icon(Icons.play_circle_fill, size: 44), SizedBox(width: 14), Expanded(child: Text('Watch the video', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17))), Icon(Icons.open_in_new)]),
          ),
        if ('${l['content'] ?? ''}'.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 16), child: Text('${l['content']}', style: Theme.of(context).textTheme.bodyLarge)),
        if ('${l['resource_url'] ?? ''}'.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48), shape: const StadiumBorder()),
              onPressed: () => launchUrl(Uri.parse('${l['resource_url']}'), mode: LaunchMode.externalApplication),
              icon: const Icon(Icons.attach_file),
              label: const Text('Open study material'),
            ),
          ),
        const SizedBox(height: 24),
        FilledButton(onPressed: _done || _busy ? null : _complete, child: Text(_done ? 'Done' : 'Mark as done')),
      ]),
    );
  }
}
