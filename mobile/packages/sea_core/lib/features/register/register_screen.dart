import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/network/api_client.dart';
import '../authentication/auth_controller.dart';
import '../authentication/login_screen.dart';

class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key});

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _password = TextEditingController();
  String _type = 'parent';
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_name, _email, _phone, _password]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(authProvider.notifier).register(
            type: _type,
            name: _name.text.trim(),
            email: _email.text.trim(),
            phone: _phone.text.trim(),
            password: _password.text,
          );
    } catch (e) {
      if (mounted) setState(() => _error = errorMessage(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthScaffold(title: 'Create account', children: [
      SegmentedButton<String>(
        segments: const [
          ButtonSegment(value: 'parent', label: Text('Parent'), icon: Icon(Icons.family_restroom)),
          ButtonSegment(value: 'student', label: Text('Student'), icon: Icon(Icons.school_outlined)),
        ],
        selected: {_type},
        onSelectionChanged: (s) => setState(() => _type = s.first),
      ),
      const SizedBox(height: 16),
      Form(
        key: _form,
        child: Column(children: [
          TextFormField(controller: _name, decoration: const InputDecoration(labelText: 'Full name', prefixIcon: Icon(Icons.badge_outlined)), textCapitalization: TextCapitalization.words, validator: (v) => (v ?? '').trim().isEmpty ? 'Enter your name' : null),
          const SizedBox(height: 14),
          TextFormField(controller: _email, decoration: const InputDecoration(labelText: 'Email', prefixIcon: Icon(Icons.mail_outline)), keyboardType: TextInputType.emailAddress, validator: (v) => (v ?? '').contains('@') ? null : 'Enter a valid email'),
          const SizedBox(height: 14),
          TextFormField(controller: _phone, decoration: const InputDecoration(labelText: 'Phone (optional)', prefixIcon: Icon(Icons.phone_outlined)), keyboardType: TextInputType.phone),
          const SizedBox(height: 14),
          TextFormField(controller: _password, obscureText: true, decoration: const InputDecoration(labelText: 'Password (8+ characters)', prefixIcon: Icon(Icons.lock_outline)), validator: (v) => (v ?? '').length < 8 ? 'At least 8 characters' : null),
        ]),
      ),
      const SizedBox(height: 10),
      const Text('Next, enter the student ID the academy gave you. You will see records after the academy approves.', style: TextStyle(fontSize: 12)),
      if (_error != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error, fontWeight: FontWeight.w600))),
      const SizedBox(height: 16),
      FilledButton(onPressed: _busy ? null : _submit, child: Text(_busy ? 'Please wait…' : 'Create account')),
      TextButton(onPressed: () => context.pop(), child: const Text('I already have an account')),
    ]);
  }
}

class ForgotScreen extends ConsumerStatefulWidget {
  const ForgotScreen({super.key});

  @override
  ConsumerState<ForgotScreen> createState() => _ForgotScreenState();
}

class _ForgotScreenState extends ConsumerState<ForgotScreen> {
  final _email = TextEditingController();
  String? _message;
  bool _busy = false;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (!_email.text.contains('@')) {
      setState(() => _message = 'Enter the email on your account.');
      return;
    }
    setState(() => _busy = true);
    try {
      final text = await ref.read(authProvider.notifier).forgotPassword(_email.text.trim());
      if (mounted) setState(() => _message = '$text Open the link in the email to set a new password.');
    } catch (e) {
      if (mounted) setState(() => _message = errorMessage(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AuthScaffold(title: 'Reset password', children: [
        TextField(controller: _email, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(labelText: 'Email', prefixIcon: Icon(Icons.mail_outline))),
        if (_message != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(_message!)),
        const SizedBox(height: 16),
        FilledButton(onPressed: _busy ? null : _send, child: const Text('Send reset link')),
        TextButton(onPressed: () => context.pop(), child: const Text('Back to sign in')),
      ]);
}
