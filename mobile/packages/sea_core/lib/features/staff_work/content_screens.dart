import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/act.dart';
import '../../core/network/api_client.dart';
import '../../core/theme/app_theme.dart';
import '../../widgets/async_view.dart';
import '../../widgets/kit.dart';
import '../../widgets/page_header.dart';
import '../authentication/auth_controller.dart';

/// Courses the team manages: create courses, add sections and lessons, upload videos.
class ContentScreen extends ConsumerWidget {
  const ContentScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    const path = '/courses/?page_size=100';
    final user = ref.watch(authProvider).valueOrNull;
    return Column(children: [
      PageHeader('Course content', subtitle: 'Sections, lessons and videos',
          trailing: user != null && user.can('courses.manage')
              ? IconButton.filled(
                  icon: const Icon(Icons.add),
                  onPressed: () async {
                    final made = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => const CourseFormScreen()));
                    if (made == true) ref.invalidate(jsonProvider(path));
                  })
              : null),
      Expanded(
        child: AsyncView(
          value: ref.watch(jsonProvider(path)),
          onRetry: () => ref.invalidate(jsonProvider(path)),
          builder: (data) {
            final rows = rowsOf(data);
            if (rows.isEmpty) return const Center(child: Text('No courses yet.'));
            return ListView.separated(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
              itemCount: rows.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (context, i) {
                final c = rows[i];
                final tone = Brand.tones[i % Brand.tones.length];
                return SoftCard(
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => CourseContentScreen(course: c))),
                  child: Row(children: [
                    CircleAvatar(backgroundColor: tone, child: Icon(Icons.menu_book, color: Brand.onTone(tone))),
                    const SizedBox(width: 14),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('${c['title']}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                      Text('${c['mode']}  ·  ${c['is_published'] == true ? 'Published' : 'Draft'}'),
                    ])),
                    const Icon(Icons.chevron_right),
                  ]),
                );
              },
            );
          },
        ),
      ),
    ]);
  }
}

class CourseContentScreen extends ConsumerWidget {
  const CourseContentScreen({super.key, required this.course});

  final Map<String, dynamic> course;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final path = '/courses/${course['id']}/outline/';
    return Scaffold(
      appBar: AppBar(title: Text('${course['title']}')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          final title = await askText(context, 'Section name', hint: 'For example Greetings and introductions');
          if (title == null || title.isEmpty || !context.mounted) return;
          final modules = ref.read(jsonProvider(path)).valueOrNull?['modules'] as List? ?? [];
          final r = await act(context, ref, (d) => d.post('/modules/', data: {'course': course['id'], 'title': title, 'position': modules.length + 1}), done: 'Section added.');
          if (r != null) ref.invalidate(jsonProvider(path));
        },
        icon: const Icon(Icons.add),
        label: const Text('Add section'),
      ),
      body: AsyncView(
        value: ref.watch(jsonProvider(path)),
        onRetry: () => ref.invalidate(jsonProvider(path)),
        builder: (d) {
          final modules = List<Map<String, dynamic>>.from(d['modules'] as List);
          if (modules.isEmpty) return const Center(child: Text('No sections yet. Add the first one.'));
          return ListView(padding: const EdgeInsets.fromLTRB(20, 12, 20, 96), children: [
            for (var m = 0; m < modules.length; m++)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: SoftCard(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Section ${m + 1}: ${modules[m]['title']}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
                    for (final l in List<Map<String, dynamic>>.from(modules[m]['lessons'] as List))
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(l['has_video'] == true ? Icons.play_circle_outline : Icons.article_outlined),
                        title: Text('${l['title']}'),
                        trailing: IconButton(
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () async {
                            if (!await confirm(context, 'Delete lesson?', 'Student progress on it is removed too.')) return;
                            if (!context.mounted) return;
                            if (await act(context, ref, (dio) => dio.delete('/lessons/${l['id']}/'), done: 'Lesson deleted.') != null) ref.invalidate(jsonProvider(path));
                          },
                        ),
                      ),
                    TextButton.icon(
                      onPressed: () async {
                        final made = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => LessonEditorScreen(moduleId: '${modules[m]['id']}', position: (modules[m]['lessons'] as List).length + 1)));
                        if (made == true) ref.invalidate(jsonProvider(path));
                      },
                      icon: const Icon(Icons.add),
                      label: const Text('Add lesson or video'),
                    ),
                  ]),
                ),
              ),
          ]);
        },
      ),
    );
  }
}

/// New lesson with optional study material link and video upload.
class LessonEditorScreen extends ConsumerStatefulWidget {
  const LessonEditorScreen({super.key, required this.moduleId, required this.position});

  final String moduleId;
  final int position;

  @override
  ConsumerState<LessonEditorScreen> createState() => _LessonEditorState();
}

class _LessonEditorState extends ConsumerState<LessonEditorScreen> {
  final _title = TextEditingController();
  final _content = TextEditingController();
  final _link = TextEditingController();
  PlatformFile? _video;
  double? _progress;
  bool _busy = false;

  @override
  void dispose() {
    _title.dispose();
    _content.dispose();
    _link.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_title.text.trim().isEmpty) return toast(context, 'Give the lesson a title.');
    setState(() => _busy = true);
    String? uid;
    if (_video != null) {
      final slot = await act(context, ref, (d) => d.post('/videos/upload-url/', data: {}));
      if (slot == null) return setState(() => _busy = false);
      uid = slot.data['video_uid'] as String;
      try {
        final form = FormData.fromMap({'file': MultipartFile.fromBytes(_video!.bytes!, filename: _video!.name)});
        await Dio().post(slot.data['upload_url'] as String, data: form, onSendProgress: (sent, total) {
          if (total > 0 && mounted) setState(() => _progress = sent / total);
        });
      } catch (_) {
        if (mounted) toast(context, 'The video could not be uploaded. Check your connection and try again.');
        return setState(() => _busy = false);
      }
    }
    if (!mounted) return;
    final r = await act(context, ref, (d) => d.post('/lessons/', data: {
          'module': widget.moduleId,
          'title': _title.text.trim(),
          'position': widget.position,
          'content': _content.text.trim(),
          if (_link.text.trim().isNotEmpty) 'resource_url': _link.text.trim(),
          if (uid != null) 'video_uid': uid,
        }), done: 'Lesson saved.');
    if (mounted) setState(() => _busy = false);
    if (r != null && mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('New lesson')),
        body: ListView(padding: const EdgeInsets.all(20), children: [
          inputField(_title, 'Lesson title', icon: Icons.title),
          inputField(_content, 'Notes or reading for students', lines: 6),
          inputField(_link, 'Study material link (PDF or page)', type: TextInputType.url, icon: Icons.link),
          SoftCard(
            onTap: _busy ? null : () async {
              final picked = await FilePicker.platform.pickFiles(type: FileType.video, withData: true);
              if (picked != null) setState(() => _video = picked.files.single);
            },
            child: Row(children: [
              const Icon(Icons.video_file_outlined, size: 36),
              const SizedBox(width: 14),
              Expanded(child: Text(_video == null ? 'Choose a video to upload' : _video!.name, style: const TextStyle(fontWeight: FontWeight.w700))),
            ]),
          ),
          if (_progress != null) Padding(padding: const EdgeInsets.only(top: 12), child: LinearProgressIndicator(value: _progress, minHeight: 8)),
          const SizedBox(height: 8),
          const Text('Videos are streamed securely and only enrolled students can play them. Large videos upload best over Wi-Fi.', style: TextStyle(fontSize: 12)),
          const SizedBox(height: 18),
          FilledButton(onPressed: _busy ? null : _save, child: Text(_busy ? 'Saving…' : 'Save lesson')),
        ]),
      );
}

/// Create a course.
class CourseFormScreen extends ConsumerStatefulWidget {
  const CourseFormScreen({super.key});

  @override
  ConsumerState<CourseFormScreen> createState() => _CourseFormState();
}

class _CourseFormState extends ConsumerState<CourseFormScreen> {
  final _title = TextEditingController();
  final _about = TextEditingController();
  final _price = TextEditingController(text: '0');
  final _weeks = TextEditingController();
  final _goals = TextEditingController();
  String _mode = 'online';
  String _level = 'beginner';
  bool _publish = false;
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_title, _about, _price, _weeks, _goals]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final title = _title.text.trim();
    if (title.isEmpty) return toast(context, 'Give the course a title.');
    final slug = '${title.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-').replaceAll(RegExp(r'^-+|-+$'), '')}-${DateTime.now().millisecondsSinceEpoch % 10000}';
    setState(() => _busy = true);
    final r = await act(context, ref, (d) => d.post('/courses/', data: {
          'title': title,
          'slug': slug,
          'description': _about.text.trim(),
          'mode': _mode,
          'level': _level,
          'price': _price.text.trim().isEmpty ? '0' : _price.text.trim(),
          if (_weeks.text.trim().isNotEmpty) 'duration_weeks': int.tryParse(_weeks.text.trim()),
          'objectives': _goals.text.trim(),
          'is_published': _publish,
        }), done: 'Course created.');
    if (mounted) setState(() => _busy = false);
    if (r != null && mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('New course')),
        body: ListView(padding: const EdgeInsets.all(20), children: [
          inputField(_title, 'Course title', icon: Icons.menu_book_outlined),
          inputField(_about, 'About the course', lines: 4),
          inputField(_goals, 'What students will learn (one per line)', lines: 4),
          DropdownButtonFormField<String>(
            initialValue: _mode,
            decoration: const InputDecoration(labelText: 'Mode'),
            items: [for (final m in ['online', 'hybrid', 'offline']) DropdownMenuItem(value: m, child: Text(m))],
            onChanged: (v) => setState(() => _mode = v ?? 'online'),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: _level,
            decoration: const InputDecoration(labelText: 'Level'),
            items: [for (final m in ['beginner', 'intermediate', 'advanced']) DropdownMenuItem(value: m, child: Text(m))],
            onChanged: (v) => setState(() => _level = v ?? 'beginner'),
          ),
          const SizedBox(height: 12),
          inputField(_price, 'Price (Rs., 0 for free)', type: TextInputType.number),
          inputField(_weeks, 'Duration (weeks)', type: TextInputType.number),
          SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Publish for students'), value: _publish, onChanged: (v) => setState(() => _publish = v)),
          const SizedBox(height: 12),
          FilledButton(onPressed: _busy ? null : _save, child: const Text('Create course')),
        ]),
      );
}
