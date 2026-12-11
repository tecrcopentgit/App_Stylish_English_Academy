import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_client.dart';
import '../../widgets/async_view.dart';
import '../../widgets/kit.dart';
import '../../widgets/page_header.dart';
import '../authentication/auth_controller.dart';
import 'student_screens.dart';

/// Students this person may see. The server limits trainers to their own batches.
class StudentsScreen extends ConsumerStatefulWidget {
  const StudentsScreen({super.key, required this.title});

  final String title;

  @override
  ConsumerState<StudentsScreen> createState() => _StudentsScreenState();
}

class _StudentsScreenState extends ConsumerState<StudentsScreen> {
  String _search = '';
  String? _gender;
  String? _standard;
  String? _course;
  String? _age;

  @override
  Widget build(BuildContext context) {
    final path = '/students/?page_size=100&search=${Uri.encodeQueryComponent(_search)}'
        '${_gender == null ? '' : '&gender=$_gender'}'
        '${_standard == null ? '' : '&standard=${Uri.encodeQueryComponent(_standard!)}'}'
        '${_course == null ? '' : '&course=$_course'}'
        '${_age == null ? '' : '&min_age=${_age!.split('-')[0]}&max_age=${_age!.split('-')[1]}'}';
    final facets = ref.watch(jsonProvider('/students/facets/')).valueOrNull;
    final standards = List<String>.from((facets is Map ? facets['standards'] : null) ?? const []);
    final courses = List<Map<String, dynamic>>.from(((facets is Map ? facets['courses'] : null) ?? const []) as List);
    final user = ref.watch(authProvider).valueOrNull;
    return Column(children: [
      PageHeader(widget.title,
          subtitle: 'Class, school and guardian details',
          trailing: user != null && user.can('students.manage')
              ? IconButton.filled(
                  icon: const Icon(Icons.person_add_alt_1),
                  onPressed: () async {
                    final made = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => const StudentFormScreen()));
                    if (made == true) ref.invalidate(jsonProvider(path));
                  })
              : null),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: TextField(
          decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Search name or ID'),
          textInputAction: TextInputAction.search,
          onSubmitted: (v) => setState(() => _search = v.trim()),
        ),
      ),
      SizedBox(
        height: 52,
        child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8), children: [
          _pick('Class', _standard, {for (final x in standards) x: x}, (v) => setState(() => _standard = v)),
          _pick('Gender', _gender, const {'female': 'Female', 'male': 'Male', 'other': 'Other'}, (v) => setState(() => _gender = v)),
          _pick('Age', _age, const {'3-6': '3 to 6', '7-10': '7 to 10', '11-14': '11 to 14', '15-18': '15 to 18', '19-99': '19+'}, (v) => setState(() => _age = v)),
          _pick('Subject', _course, {for (final c in courses) '${c['id']}': '${c['name']}'}, (v) => setState(() => _course = v)),
        ]),
      ),
      Expanded(
        child: AsyncView(
          value: ref.watch(jsonProvider(path)),
          onRetry: () => ref.invalidate(jsonProvider(path)),
          builder: (data) {
            final rows = rowsOf(data);
            if (rows.isEmpty) return const Center(child: Text('No students found.'));
            return ListView.separated(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
              itemCount: rows.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (context, i) {
                final r = rows[i];
                final detail = [if ('${r['standard'] ?? ''}'.isNotEmpty) '${r['standard']}', if ('${r['school'] ?? ''}'.isNotEmpty) '${r['school']}'].join('  ·  ');
                return SoftCard(
                  onTap: () async {
                    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => StudentDetailScreen(id: '${r['id']}')));
                    ref.invalidate(jsonProvider(path));
                  },
                  child: Row(children: [
                    Avatar('${r['full_name']}', photo: r['photo'] as String?, index: i),
                    const SizedBox(width: 14),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('${r['full_name']}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                      Text('${r['student_code']}  ·  ${r['status']}${r['age'] == null ? '' : '  ·  ${r['age']} yrs'}'),
                      if (detail.isNotEmpty) Text(detail, maxLines: 1, overflow: TextOverflow.ellipsis),
                    ])),
                  ]),
                );
              },
            );
          },
        ),
      ),
    ]);
  }

  /// One filter pill: tap to choose a value, or clear it.
  Widget _pick(String label, String? value, Map<String, String> options, ValueChanged<String?> onChanged) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: PopupMenuButton<String>(
        onSelected: (v) => onChanged(v == '' ? null : v),
        itemBuilder: (_) => [
          if (value != null) const PopupMenuItem(value: '', child: Text('Show all')),
          for (final e in options.entries) PopupMenuItem(value: e.key, child: Text(e.value)),
        ],
        child: Chip(
          label: Text(value == null ? label : '$label: ${options[value] ?? value}'),
          backgroundColor: value == null ? null : Theme.of(context).colorScheme.primaryContainer,
        ),
      ),
    );
  }
}
