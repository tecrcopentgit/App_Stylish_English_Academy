import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/network/act.dart';
import '../../core/network/api_client.dart';
import '../../core/theme/app_theme.dart';
import '../../widgets/async_view.dart';
import '../../widgets/charts.dart';
import '../../widgets/kit.dart';
import '../../widgets/page_header.dart';
import '../authentication/auth_controller.dart';
import 'photo.dart';

/// All staff, with a search box and an Add button for people who manage staff.
class StaffListScreen extends ConsumerStatefulWidget {
  const StaffListScreen({super.key});

  @override
  ConsumerState<StaffListScreen> createState() => _StaffListState();
}

class _StaffListState extends ConsumerState<StaffListScreen> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    const path = '/staff/?page_size=100';
    final user = ref.watch(authProvider).valueOrNull;
    return Column(children: [
      PageHeader('Staff', subtitle: 'Trainers, counsellors and office team',
          trailing: user != null && user.can('staff.manage')
              ? IconButton.filled(
                  onPressed: () async {
                    final made = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => const StaffFormScreen()));
                    if (made == true) ref.invalidate(jsonProvider(path));
                  },
                  icon: const Icon(Icons.person_add_alt_1))
              : null),
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
        child: TextField(onChanged: (v) => setState(() => _q = v.toLowerCase()), decoration: const InputDecoration(hintText: 'Search name or ID', prefixIcon: Icon(Icons.search))),
      ),
      Expanded(
        child: AsyncView(
          value: ref.watch(jsonProvider(path)),
          onRetry: () => ref.invalidate(jsonProvider(path)),
          builder: (data) {
            final rows = rowsOf(data).where((r) => '${r['full_name']} ${r['staff_code']}'.toLowerCase().contains(_q)).toList();
            if (rows.isEmpty) return const Center(child: Text('No staff found.'));
            return ListView.separated(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
              itemCount: rows.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (context, i) {
                final r = rows[i];
                return SoftCard(
                  onTap: () async {
                    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => StaffDetailScreen(id: '${r['id']}')));
                    ref.invalidate(jsonProvider(path));
                  },
                  child: Row(children: [
                    Avatar('${r['full_name']}', photo: r['photo'] as String?, index: i),
                    const SizedBox(width: 14),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('${r['full_name']}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                      Text('${r['role_name'] ?? ''}  ·  ${r['staff_code']}'),
                    ])),
                    Chip(label: Text('${r['status']}'), visualDensity: VisualDensity.compact),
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

/// One person: details, performance chart, salary history and the admin actions.
class StaffDetailScreen extends ConsumerWidget {
  const StaffDetailScreen({super.key, required this.id});

  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final path = '/staff/$id/';
    final stats = '/analytics/staff/$id/';
    final me = ref.watch(authProvider).valueOrNull;
    void refresh() {
      ref.invalidate(jsonProvider(path));
      ref.invalidate(jsonProvider(stats));
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Staff member')),
      body: AsyncView(
        value: ref.watch(jsonProvider(path)),
        onRetry: refresh,
        builder: (s) {
          final manage = me?.can('staff.manage') ?? false;
          final pay = me?.can('salary.manage') ?? false;
          final name = '${s['full_name']}';
          final phone = '${s['phone'] ?? ''}';
          return ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 32), children: [
            Center(
              child: GestureDetector(
                onTap: manage ? () async { if (await pickAndUploadPhoto(context, ref, '/staff/$id/photo/')) refresh(); } : null,
                child: Stack(alignment: Alignment.bottomRight, children: [
                  Avatar(name, photo: s['photo'] as String?, size: 110),
                  if (manage) const CircleAvatar(radius: 16, backgroundColor: Brand.sun, child: Icon(Icons.camera_alt, size: 16, color: Brand.navy)),
                ]),
              ),
            ),
            const SizedBox(height: 12),
            Center(child: Text(name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 22))),
            Center(child: Text('${s['role_name'] ?? ''}  ·  ${s['staff_code']}')),
            const SizedBox(height: 16),
            SoftCard(
              child: Column(children: [
                InfoRow('Department', s['department_name']),
                InfoRow('Designation', s['designation']),
                InfoRow('Status', s['status']),
                InfoRow('Joined', s['joining_date']),
                InfoRow('Age', s['age']),
                InfoRow('Phone', phone),
                InfoRow('Email', s['email']),
                InfoRow('Education', s['qualification']),
                InfoRow('Experience', s['experience_years'] == null ? null : '${s['experience_years']} years'),
                InfoRow('Address', s['address']),
                InfoRow('Emergency', s['emergency_contact']),
                if (s['monthly_salary'] != null) InfoRow('Monthly salary', rupees(s['monthly_salary'])),
                InfoRow('Login', s['login_active'] == true ? 'Active' : 'Switched off'),
              ]),
            ),
            const SectionTitle('Performance'),
            _Performance(id: id, showSalary: pay || (me?.can('salary.view') ?? false)),
            if (manage || pay) ...[
              const SectionTitle('Manage'),
              Wrap(spacing: 10, runSpacing: 10, children: [
                if (phone.isNotEmpty) _Action(Icons.call, 'Call', () => launchUrl(Uri.parse('tel:$phone'))),
                if (pay)
                  _Action(Icons.payments_outlined, 'Set salary', () async {
                    final v = await askText(context, 'Monthly salary (Rs.)', initial: '${s['monthly_salary'] ?? ''}', type: TextInputType.number);
                    if (v == null || !context.mounted) return;
                    if (await act(context, ref, (d) => d.patch(path, data: {'monthly_salary': v}), done: 'Salary updated.') != null) refresh();
                  }),
                if (manage)
                  _Action(Icons.star_outline, 'Add evaluation', () async {
                    final score = await askText(context, 'Score for this month (1 to 10)', type: TextInputType.number);
                    if (score == null || !context.mounted) return;
                    final note = await askText(context, 'Remarks (optional)');
                    if (note == null || !context.mounted) return;
                    final now = DateTime.now();
                    final month = isoDate(DateTime(now.year, now.month, 1));
                    final reply = await act(context, ref, (d) => d.post('/evaluations/', data: {'staff': id, 'month': month, 'score': int.tryParse(score) ?? 0, 'remarks': note}), done: 'Evaluation saved.');
                    if (reply != null) refresh();
                  }),
                if (manage)
                  _Action(Icons.key, 'Reset password', () async {
                    final v = await askText(context, 'New password (10+ characters)', obscure: true);
                    if (v == null || !context.mounted) return;
                    await act(context, ref, (d) => d.post('/accounts/status/', data: {'identifier': s['email'], 'password': v}));
                  }),
                if (manage)
                  _Action(s['login_active'] == true ? Icons.lock_outline : Icons.lock_open, s['login_active'] == true ? 'Switch off login' : 'Switch on login', () async {
                    final on = s['login_active'] != true;
                    if (!on && !await confirm(context, 'Switch off login?', '$name will no longer be able to sign in. Their records stay.')) return;
                    if (!context.mounted) return;
                    if (await act(context, ref, (d) => d.post('/accounts/status/', data: {'identifier': s['email'], 'is_active': on})) != null) refresh();
                  }),
                if (manage && s['status'] != 'left')
                  _Action(Icons.person_remove_outlined, 'Remove staff', () async {
                    if (!await confirm(context, 'Remove $name?', 'Their login is switched off. Salary and attendance history are kept for your records.')) return;
                    if (!context.mounted) return;
                    if (await act(context, ref, (d) => d.patch(path, data: {'status': 'left'}), done: 'Staff member removed.') != null && context.mounted) Navigator.pop(context);
                  }),
              ]),
            ],
          ]);
        },
      ),
    );
  }
}

class _Action extends StatelessWidget {
  const _Action(this.icon, this.label, this.onTap);

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
        onPressed: onTap,
        icon: Icon(icon, size: 18),
        label: Text(label),
        style: OutlinedButton.styleFrom(minimumSize: const Size(0, 46), shape: const StadiumBorder(), padding: const EdgeInsets.symmetric(horizontal: 16)),
      );
}

class _Performance extends ConsumerWidget {
  const _Performance({required this.id, required this.showSalary});

  final String id;
  final bool showSalary;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final path = '/analytics/staff/$id/';
    return AsyncView(
      value: ref.watch(jsonProvider(path)),
      onRetry: () => ref.invalidate(jsonProvider(path)),
      builder: (d) {
        final evals = List<Map<String, dynamic>>.from(d['evaluations'] as List);
        final parts = Map<String, dynamic>.from(d['components'] as Map);
        final salary = d['salary_history'] == null ? <Map<String, dynamic>>[] : List<Map<String, dynamic>>.from(d['salary_history'] as List);
        final teaching = d['teaching'] as Map?;
        final assigned = d['assigned_students'] as Map?;
        return Column(children: [
          SoftCard(
            child: Row(children: [
              RingGauge(d['score'] == null ? null : numOf(d['score']), label: d['category'] == null ? 'No data' : '${d['category']}', color: Brand.blue),
              const SizedBox(width: 18),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Trend: ${d['trend'] ?? 'not enough data'}', style: const TextStyle(fontWeight: FontWeight.w700)),
                Text('Attendance: ${d['attendance_percent'] == null ? '—' : '${d['attendance_percent']}%'}'),
                Text('Tasks done: ${d['tasks']['done']} of ${d['tasks']['total']}'),
              ])),
            ]),
          ),
          if (parts.isNotEmpty) ...[
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: SoftCard(child: Column(children: [
                for (final e in parts.entries.toList().asMap().entries)
                  SkillBar(e.value.key.replaceAll('_', ' '), numOf(e.value.value), Brand.tones[e.key % Brand.tones.length]),
              ])),
            ),
          ],
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: SoftCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Monthly evaluation (out of 10)', style: TextStyle(fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              LineChartView(labels: [for (final e in evals) (e['month'] as String).split(' ').first], values: [for (final e in evals) numOf(e['score'])], top: 10),
            ])),
          ),
          if (assigned != null) ...[
            const SectionTitle('Students in their care'),
            SoftCard(
              child: Column(children: [
                InfoRow('Students', assigned['students']),
                InfoRow('Average result', assigned['average_score'] == null ? null : '${assigned['average_score']}%'),
                InfoRow('Attendance', assigned['attendance'] == null ? null : '${assigned['attendance']}%'),
              ]),
            ),
          ],
          if (teaching != null) ...[
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: SoftCard(child: Column(children: [
                InfoRow('Batches', teaching['batches']),
                InfoRow('Students', teaching['students']),
                InfoRow('Classes taken', teaching['classes_taken']),
                InfoRow('Student average', teaching['average_student_score'] == null ? null : '${teaching['average_student_score']}%'),
                InfoRow('Student attendance', teaching['student_attendance'] == null ? null : '${teaching['student_attendance']}%'),
              ])),
            ),
          ],
          if (showSalary && salary.isNotEmpty) ...[
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: SoftCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Salary by month (Rs.)', style: TextStyle(fontWeight: FontWeight.w800)),
                const SizedBox(height: 8),
                BarChartView(labels: [for (final r in salary) (r['month'] as String).split(' ').first], values: [for (final r in salary) numOf(r['net'])], color: Brand.plum),
                Text('Paid: ${salary.where((r) => r['paid'] == true).length} of ${salary.length} months', style: const TextStyle(fontSize: 12)),
              ])),
            ),
          ],
          const SizedBox(height: 8),
          Text('${d['criteria']}', style: const TextStyle(fontSize: 11)),
        ]);
      },
    );
  }
}

/// Add a staff member and create their login in one step.
class StaffFormScreen extends ConsumerStatefulWidget {
  const StaffFormScreen({super.key});

  @override
  ConsumerState<StaffFormScreen> createState() => _StaffFormState();
}

class _StaffFormState extends ConsumerState<StaffFormScreen> {
  final _c = {for (final k in ['full_name', 'email', 'phone', 'password', 'staff_code', 'designation', 'qualification', 'experience_years', 'monthly_salary', 'address', 'emergency_contact']) k: TextEditingController()};
  String? _role;
  String? _department;
  DateTime _joined = DateTime.now();
  DateTime? _born;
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
    if (t['full_name']!.isEmpty || t['email']!.isEmpty || t['password']!.isEmpty || t['staff_code']!.isEmpty || _role == null) {
      return toast(context, 'Name, email, password, staff ID and role are needed.');
    }
    final body = <String, dynamic>{
      ...t..removeWhere((k, v) => v.isEmpty),
      'role': _role,
      'joining_date': isoDate(_joined),
      if (_department != null) 'department': _department,
      if (_born != null) 'date_of_birth': isoDate(_born!),
    };
    setState(() => _busy = true);
    final reply = await act(context, ref, (d) => d.post('/staff/', data: body), done: 'Staff member added.');
    if (mounted) setState(() => _busy = false);
    if (reply != null && mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(authProvider).valueOrNull;
    return Scaffold(
      appBar: AppBar(title: const Text('Add staff')),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        inputField(_c['full_name']!, 'Full name', icon: Icons.person_outline),
        inputField(_c['staff_code']!, 'Staff ID', icon: Icons.badge_outlined),
        AsyncView(
          value: ref.watch(jsonProvider('/roles/?page_size=50')),
          onRetry: () => ref.invalidate(jsonProvider('/roles/?page_size=50')),
          builder: (data) {
            final roles = rowsOf(data).where((r) => !{'student', 'parent', 'super_admin'}.contains(r['slug'])).toList();
            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: DropdownButtonFormField<String>(
                initialValue: _role,
                decoration: const InputDecoration(labelText: 'Role'),
                items: [for (final r in roles) DropdownMenuItem(value: '${r['slug']}', child: Text('${r['name']}'))],
                onChanged: (v) => setState(() => _role = v),
              ),
            );
          },
        ),
        AsyncView(
          value: ref.watch(jsonProvider('/departments/?page_size=50')),
          onRetry: () => ref.invalidate(jsonProvider('/departments/?page_size=50')),
          builder: (data) => Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: DropdownButtonFormField<String>(
              initialValue: _department,
              decoration: const InputDecoration(labelText: 'Department'),
              items: [for (final r in rowsOf(data)) DropdownMenuItem(value: '${r['id']}', child: Text('${r['name']}'))],
              onChanged: (v) => setState(() => _department = v),
            ),
          ),
        ),
        inputField(_c['designation']!, 'Designation'),
        inputField(_c['email']!, 'Email (used to sign in)', type: TextInputType.emailAddress, icon: Icons.mail_outline),
        inputField(_c['phone']!, 'Phone', type: TextInputType.phone, icon: Icons.phone_outlined),
        inputField(_c['password']!, 'Starting password (10+ characters)', obscure: true, icon: Icons.lock_outline),
        inputField(_c['qualification']!, 'Education'),
        inputField(_c['experience_years']!, 'Experience (years)', type: TextInputType.number),
        if (me?.can('salary.manage') ?? false) inputField(_c['monthly_salary']!, 'Monthly salary (Rs.)', type: TextInputType.number),
        inputField(_c['address']!, 'Address', lines: 2),
        inputField(_c['emergency_contact']!, 'Emergency contact'),
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Joining date'),
          trailing: Text(isoDate(_joined), style: const TextStyle(fontWeight: FontWeight.w700)),
          onTap: () async {
            final d = await pickDate(context, initial: _joined);
            if (d != null) setState(() => _joined = d);
          },
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Date of birth'),
          trailing: Text(_born == null ? 'Choose' : isoDate(_born!), style: const TextStyle(fontWeight: FontWeight.w700)),
          onTap: () async {
            final d = await pickDate(context, initial: _born ?? DateTime(1995));
            if (d != null) setState(() => _born = d);
          },
        ),
        const SizedBox(height: 12),
        FilledButton(onPressed: _busy ? null : _save, child: const Text('Add staff member')),
      ]),
    );
  }
}
