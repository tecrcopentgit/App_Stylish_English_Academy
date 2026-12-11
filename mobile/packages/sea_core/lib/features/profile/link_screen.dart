import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_client.dart';
import '../../widgets/kit.dart';
import '../authentication/auth_controller.dart';

class LinkScreen extends ConsumerStatefulWidget {
  const LinkScreen({super.key});

  @override
  ConsumerState<LinkScreen> createState() => _LinkScreenState();
}

class _LinkScreenState extends ConsumerState<LinkScreen> {
  final _code = TextEditingController();
  String _relation = 'mother';
  bool _busy = false;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_code.text.trim().isEmpty) return toast(context, 'Enter the student ID.');
    setState(() => _busy = true);
    try {
      final user = ref.read(authProvider).valueOrNull;
      final r = await ref.read(apiProvider).dio.post('/access-requests/', data: {
        'student_code': _code.text.trim(),
        if (user?.role == 'parent') 'relation': _relation,
      });
      if (mounted) {
        toast(context, '${r.data['detail']}');
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (mounted) toast(context, errorMessage(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final parent = ref.watch(authProvider).valueOrNull?.role == 'parent';
    return Scaffold(
      appBar: AppBar(title: const Text('Link a student')),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        const Text('Enter the student ID printed on the admission form. The academy checks every request before records are shown.'),
        const SizedBox(height: 18),
        TextField(controller: _code, textCapitalization: TextCapitalization.characters, decoration: const InputDecoration(labelText: 'Student ID', prefixIcon: Icon(Icons.tag))),
        if (parent) ...[
          const SizedBox(height: 14),
          DropdownButtonFormField<String>(
            initialValue: _relation,
            decoration: const InputDecoration(labelText: 'Your relationship'),
            items: const [
              DropdownMenuItem(value: 'mother', child: Text('Mother')),
              DropdownMenuItem(value: 'father', child: Text('Father')),
              DropdownMenuItem(value: 'guardian', child: Text('Guardian')),
            ],
            onChanged: (v) => setState(() => _relation = v ?? 'mother'),
          ),
        ],
        const SizedBox(height: 22),
        FilledButton(onPressed: _busy ? null : _send, child: const Text('Send request')),
      ]),
    );
  }
}
