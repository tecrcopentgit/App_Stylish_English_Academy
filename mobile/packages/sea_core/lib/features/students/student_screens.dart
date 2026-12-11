import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/network/act.dart';
import '../../core/network/api_client.dart';
import '../../core/theme/app_theme.dart';
import '../../widgets/async_view.dart';
import '../../widgets/charts.dart';
import '../../widgets/kit.dart';
import '../authentication/auth_controller.dart';
import '../performance/results.dart';
import '../staff_admin/finance_screen.dart';
import '../staff_admin/photo.dart';

/// One student: profile, guardians, performance charts and fees.
class StudentDetailScreen extends ConsumerWidget {
  const StudentDetailScreen({super.key, required this.id});

  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final path = '/students/$id/';
    final me = ref.watch(authProvider).valueOrNull;
    void refresh() => ref.invalidate(jsonProvider(path));
    return Scaffold(
      appBar: AppBar(title: const Text('Student')),
      body: AsyncView(
        value: ref.watch(jsonProvider(path)),
        onRetry: refresh,
        builder: (s) {
          final manage = me?.can('students.manage') ?? false;
          final name = '${s['full_name']}';
          final guardians = List<Map<String, dynamic>>.from((s['guardians'] ?? []) as List);
          return ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 32), children: [
            Center(
              child: GestureDetector(
                onTap: manage ? () async { if (await pickAndUploadPhoto(context, ref, '/students/$id/photo/')) refresh(); } : null,
                child: Stack(alignment: Alignment.bottomRight, children: [
                  Avatar(name, photo: s['photo'] as String?, size: 110),
                  if (manage) const CircleAvatar(radius: 16, backgroundColor: Brand.sun, child: Icon(Icons.camera_alt, size: 16, color: Brand.navy)),
                ]),
              ),
            ),
            const SizedBox(height: 12),
            Center(child: Text(name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 22))),
            Center(child: Text('${s['student_code']}  ·  ${s['status']}')),
            const SizedBox(height: 16),
            SoftCard(
              child: Column(children: [
                InfoRow('Studying in', s['standard']),
                InfoRow('Gender', '${s['gender'] ?? ''}'.isEmpty ? null : '${s['gender']}'),
                InfoRow('School', s['school']),
                InfoRow('Age', s['age']),
                if (s.containsKey('date_of_birth')) InfoRow('Date of birth', s['date_of_birth']),
                if (s.containsKey('phone')) InfoRow('Phone', s['phone']),
                if (s.containsKey('email')) InfoRow('Email', s['email']),
                if (s.containsKey('address')) InfoRow('Address', s['address']),
                InfoRow('Admitted', s['admission_date']),
                InfoRow('Looked after by', s['assigned_staff_name'] ?? 'Not assigned yet'),
              ]),
            ),
            const SectionTitle('Parents and guardians'),
            if (guardians.isEmpty) const Text('No guardian linked yet.'),
            for (final g in guardians)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: SoftCard(
                  child: Row(children: [
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('${g['name']}', style: const TextStyle(fontWeight: FontWeight.w800)),
                      Text('${g['relation']}${g['verified'] == true ? '' : '  ·  not verified'}'),
                      if ('${g['phone'] ?? ''}'.isNotEmpty) Text('${g['phone']}'),
                      if ('${g['email'] ?? ''}'.isNotEmpty) Text('${g['email']}'),
                    ])),
                    if ('${g['phone'] ?? ''}'.isNotEmpty) IconButton.filledTonal(onPressed: () => launchUrl(Uri.parse('tel:${g['phone']}')), icon: const Icon(Icons.call)),
                  ]),
                ),
              ),
            if (me != null && me.role != 'student' && me.role != 'parent') ...[
              const SectionTitle('Staff in charge'),
              SoftCard(
                child: Row(children: [
                  Expanded(child: Text('${s['assigned_staff_name'] ?? 'Nobody yet'}', style: const TextStyle(fontWeight: FontWeight.w700))),
                  FilledButton(
                    style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
                    onPressed: () => _assign(context, ref, s, refresh),
                    child: Text(s['assigned_staff'] == null ? 'Assign' : 'Change'),
                  ),
                ]),
              ),
              const SectionTitle('Attendance'),
              _StudentAttendance(id: id),
            ],
            const SectionTitle('Student sign-in'),
            SoftCard(
              child: s['login'] == null
                  ? Row(children: [
                      const Expanded(child: Text('No account yet. Create one so this student can open the Student app.')),
                      if (manage)
                        FilledButton(
                          style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
                          onPressed: () async {
                            final who = await askText(context, 'Student email or phone', hint: 'name@example.com or 98XXXXXXXX');
                            if (who == null || who.isEmpty || !context.mounted) return;
                            final pass = await askText(context, 'Set a password (10+ characters)', obscure: true);
                            if (pass == null || pass.isEmpty || !context.mounted) return;
                            final body = <String, dynamic>{who.contains('@') ? 'email' : 'phone': who, 'password': pass};
                            if (await act(context, ref, (d) => d.post('/students/$id/create-login/', data: body)) != null) refresh();
                          },
                          child: const Text('Create'),
                        ),
                    ])
                  : Row(children: [
                      Expanded(child: Text('Signs in as ${s['login']}', style: const TextStyle(fontWeight: FontWeight.w700))),
                      if (manage)
                        OutlinedButton(
                          style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44), shape: const StadiumBorder()),
                          onPressed: () async {
                            final pass = await askText(context, 'New password (10+ characters)', obscure: true);
                            if (pass == null || pass.isEmpty || !context.mounted) return;
                            await act(context, ref, (d) => d.post('/accounts/status/', data: {'identifier': s['login'], 'password': pass}));
                          },
                          child: const Text('Reset password'),
                        ),
                    ]),
            ),
            const SectionTitle('Performance'),
            _StudentPerformance(id: id),
            const SectionTitle('Tests, school results and talents'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 0),
              child: ResultsPanel(studentId: id, canRecord: me != null && (me.can('performance.record') || me.can('students.manage'))),
            ),
            const SectionTitle('Fees'),
            _StudentFees(id: id),
            if (manage) ...[
              const SectionTitle('Manage'),
              Wrap(spacing: 10, runSpacing: 10, children: [
                for (final status in ['active', 'inactive', 'suspended', 'completed'])
                  if (s['status'] != status)
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44), shape: const StadiumBorder()),
                      onPressed: () async {
                        if (!await confirm(context, 'Mark as $status?', 'You can change this again later. Records are kept.')) return;
                        if (!context.mounted) return;
                        if (await act(context, ref, (d) => d.patch(path, data: {'status': status}), done: 'Status updated.') != null) refresh();
                      },
                      child: Text('Mark $status'),
                    ),
              ]),
            ],
          ]);
        },
      ),
    );
  }
}

class _StudentPerformance extends ConsumerWidget {
  const _StudentPerformance({required this.id});

  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final path = '/analytics/student/$id/';
    return AsyncView(
      value: ref.watch(jsonProvider(path)),
      onRetry: () => ref.invalidate(jsonProvider(path)),
      builder: (d) {
        final skills = List<Map<String, dynamic>>.from(d['skills'] as List);
        final tips = List<String>.from(d['recommendations'] as List);
        return Column(children: [
          SoftCard(
            child: Row(children: [
              RingGauge((d['combined_percent'] ?? d['overall_percent']) == null ? null : numOf(d['combined_percent'] ?? d['overall_percent']), label: '${d['category']}', color: Brand.blue),
              const SizedBox(width: 18),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Attendance: ${d['attendance_percent'] ?? '—'}${d['attendance_percent'] == null ? '' : '%'}'),
                Text('Homework: ${d['homework_percent'] ?? '—'}${d['homework_percent'] == null ? '' : '%'}'),
                Text('Trend: ${d['trend'] ?? '—'}'),
                Text('Consistency: ${d['consistency'] ?? '—'}'),
              ])),
            ]),
          ),
          if (skills.isNotEmpty) ...[
            const SizedBox(height: 12),
            SizedBox(width: double.infinity, child: SoftCard(child: BarChartView(labels: [for (final s in skills) '${s['skill']}'.substring(0, 3)], values: [for (final s in skills) numOf(s['latest'])], color: Brand.blue))),
            const SizedBox(height: 12),
            SizedBox(width: double.infinity, child: SoftCard(child: Column(children: [for (var i = 0; i < skills.length; i++) SkillBar('${skills[i]['skill']}', numOf(skills[i]['latest']), Brand.tones[i % Brand.tones.length])]))),
          ],
          for (final t in tips) Padding(padding: const EdgeInsets.only(top: 10), child: SizedBox(width: double.infinity, child: SoftCard(child: Text(t)))),
          const SizedBox(height: 6),
          Text('${d['criteria']}', style: const TextStyle(fontSize: 11)),
        ]);
      },
    );
  }
}

class _StudentFees extends ConsumerWidget {
  const _StudentFees({required this.id});

  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final path = '/invoices/?student=$id&page_size=50';
    final can = ref.watch(authProvider).valueOrNull?.can('finance.manage') ?? false;
    return Column(children: [
      AsyncView(
        value: ref.watch(jsonProvider(path)),
        onRetry: () => ref.invalidate(jsonProvider(path)),
        builder: (data) {
          final rows = rowsOf(data).where((r) => r['cancelled'] != true).toList();
          if (rows.isEmpty) return const Align(alignment: Alignment.centerLeft, child: Text('No fees raised.'));
          return Column(children: [for (final r in rows) Padding(padding: const EdgeInsets.only(bottom: 10), child: FeeCard(invoice: r, onChanged: () => ref.invalidate(jsonProvider(path))))]);
        },
      ),
      if (can)
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(46), shape: const StadiumBorder()),
          icon: const Icon(Icons.add),
          label: const Text('Add a fee'),
          onPressed: () async {
            final title = await askText(context, 'What is the fee for?', hint: 'For example Term 2 fee');
            if (title == null || title.isEmpty || !context.mounted) return;
            final amount = await askText(context, 'Amount (Rs.)', type: TextInputType.number);
            if (amount == null || !context.mounted) return;
            final due = await pickDate(context, initial: DateTime.now().add(const Duration(days: 14)));
            if (due == null || !context.mounted) return;
            final r = await act(context, ref, (d) => d.post('/invoices/', data: {'student': id, 'title': title, 'amount': amount, 'due_date': isoDate(due), 'kind': 'other'}), done: 'Fee added.');
            if (r != null) ref.invalidate(jsonProvider(path));
          },
        ),
    ]);
  }
}

/// Admit a new student.
class StudentFormScreen extends ConsumerStatefulWidget {
  const StudentFormScreen({super.key});

  @override
  ConsumerState<StudentFormScreen> createState() => _StudentFormState();
}

class _StudentFormState extends ConsumerState<StudentFormScreen> {
  final _c = {for (final k in ['full_name', 'student_code', 'standard', 'school', 'phone', 'email', 'address']) k: TextEditingController()};
  String? _gender;
  DateTime? _born;
  DateTime _admitted = DateTime.now();
  bool _busy = false;

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final t = {for (final e in _c.entries) e.key: e.value.text.trim()};
    if (t['full_name']!.isEmpty || t['student_code']!.isEmpty) return toast(context, 'Name and student ID are needed.');
    final body = <String, dynamic>{...t..removeWhere((k, v) => v.isEmpty), 'admission_date': isoDate(_admitted), 'status': 'active', if (_gender != null) 'gender': _gender, if (_born != null) 'date_of_birth': isoDate(_born!)};
    setState(() => _busy = true);
    final reply = await act(context, ref, (d) => d.post('/students/', data: body), done: 'Student admitted.');
    if (mounted) setState(() => _busy = false);
    if (reply != null && mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Admit student')),
        body: ListView(padding: const EdgeInsets.all(20), children: [
          inputField(_c['full_name']!, 'Full name', icon: Icons.person_outline),
          inputField(_c['student_code']!, 'Student ID', icon: Icons.tag),
          inputField(_c['standard']!, 'Studying in (class)', icon: Icons.school_outlined),
          DropdownButtonFormField<String>(
            initialValue: _gender,
            decoration: const InputDecoration(labelText: 'Gender', prefixIcon: Icon(Icons.wc_outlined)),
            items: const [
              DropdownMenuItem(value: 'female', child: Text('Female')),
              DropdownMenuItem(value: 'male', child: Text('Male')),
              DropdownMenuItem(value: 'other', child: Text('Other')),
            ],
            onChanged: (v) => setState(() => _gender = v),
          ),
          const SizedBox(height: 14),
          inputField(_c['school']!, 'School name'),
          inputField(_c['phone']!, 'Phone', type: TextInputType.phone, icon: Icons.phone_outlined),
          inputField(_c['email']!, 'Email (optional)', type: TextInputType.emailAddress, icon: Icons.mail_outline),
          inputField(_c['address']!, 'Address', lines: 2),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Date of birth'),
            trailing: Text(_born == null ? 'Choose' : isoDate(_born!), style: const TextStyle(fontWeight: FontWeight.w700)),
            onTap: () async {
              final d = await pickDate(context, initial: _born ?? DateTime(2012));
              if (d != null) setState(() => _born = d);
            },
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Admission date'),
            trailing: Text(isoDate(_admitted), style: const TextStyle(fontWeight: FontWeight.w700)),
            onTap: () async {
              final d = await pickDate(context, initial: _admitted);
              if (d != null) setState(() => _admitted = d);
            },
          ),
          const SizedBox(height: 12),
          FilledButton(onPressed: _busy ? null : _save, child: const Text('Admit student')),
          const SizedBox(height: 8),
          const Text('Link the parent from the web portal, or ask them to register and send a link request.', style: TextStyle(fontSize: 12)),
        ]),
      );
}


/// Who looks after this student. Managers pick any staff member; other staff can take or hand over.
Future<void> _assign(BuildContext context, WidgetRef ref, Map<String, dynamic> s, VoidCallback refresh) async {
  final me = ref.read(authProvider).valueOrNull;
  final manager = me != null && (me.can('students.manage') || me.can('staff.manage'));
  Object? choice; // staff id, 'me', or '' for nobody
  if (manager) {
    final staff = rowsOf(await ref.read(apiProvider).dio.get('/staff/', queryParameters: {'page_size': 100}).then((r) => r.data));
    if (!context.mounted) return;
    choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (_) => ListView(shrinkWrap: true, children: [
        const ListTile(title: Text('Assign to', style: TextStyle(fontWeight: FontWeight.w800))),
        for (final m in staff.where((m) => m['status'] != 'left'))
          ListTile(leading: const Icon(Icons.badge_outlined), title: Text('${m['full_name']}'), subtitle: Text('${m['role_name'] ?? ''}'), onTap: () => Navigator.pop(context, '${m['id']}')),
        ListTile(leading: const Icon(Icons.person_off_outlined), title: const Text('Remove assignment'), onTap: () => Navigator.pop(context, '')),
      ]),
    );
  } else {
    choice = s['assigned_staff'] == null ? 'me' : '';
    if (!await confirm(context, s['assigned_staff'] == null ? 'Take this student?' : 'Release this student?', s['assigned_staff'] == null ? 'They will appear under your care.' : 'They will no longer be under your care.')) return;
  }
  if (choice == null || !context.mounted) return;
  final value = choice == '' ? null : choice;
  if (await act(context, ref, (d) => d.post('/students/${s['id']}/assign/', data: {'staff': value})) != null) refresh();
}

class _StudentAttendance extends ConsumerWidget {
  const _StudentAttendance({required this.id});

  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final path = '/day-attendance/history/?student=$id&days=60';
    return AsyncView(
      value: ref.watch(jsonProvider(path)),
      onRetry: () => ref.invalidate(jsonProvider(path)),
      builder: (d) {
        final rows = rowsOf(d['rows']);
        if (rows.isEmpty) return const SoftCard(child: Text('No attendance marked yet.'));
        return SoftCard(
          child: Row(children: [
            RingGauge(numOf(d['rate']), label: 'Last 60 days'),
            const SizedBox(width: 18),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              for (final r in rows.take(5))
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Text('${r['date']}   ${'${r['status']}'.toUpperCase()}', style: TextStyle(fontWeight: FontWeight.w700, color: r['status'] == 'absent' ? Colors.redAccent : null)),
                ),
            ])),
          ]),
        );
      },
    );
  }
}
