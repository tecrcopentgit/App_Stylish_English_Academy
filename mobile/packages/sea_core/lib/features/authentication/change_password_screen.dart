import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_client.dart';
import '../../widgets/kit.dart';
import 'auth_controller.dart';
import 'login_screen.dart';

/// Shown when someone signs in with a starter password. Nothing else works until it is changed.
class ChangePasswordScreen extends ConsumerStatefulWidget {
  const ChangePasswordScreen({super.key});

  @override
  ConsumerState<ChangePasswordScreen> createState() => _ChangePasswordState();
}

class _ChangePasswordState extends ConsumerState<ChangePasswordScreen> {
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _again = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    _again.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_next.text.length < 10) return setState(() => _error = 'Use at least 10 characters.');
    if (_next.text != _again.text) return setState(() => _error = 'The two new passwords do not match.');
    if (_next.text == _current.text) return setState(() => _error = 'Choose a different password from the starter one.');
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(authProvider.notifier).changePassword(_current.text, _next.text);
    } catch (e) {
      if (mounted) setState(() => _error = errorMessage(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AuthScaffold(title: 'Set your password', children: [
        const Text('You signed in with a starter password. Choose your own now. You will then sign in again with it.'),
        const SizedBox(height: 16),
        inputField(_current, 'Starter password', obscure: true, icon: Icons.lock_outline),
        inputField(_next, 'New password (10+ characters)', obscure: true, icon: Icons.lock_reset),
        inputField(_again, 'Repeat new password', obscure: true, icon: Icons.lock_reset),
        if (_error != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error, fontWeight: FontWeight.w600))),
        FilledButton(onPressed: _busy ? null : _save, child: Text(_busy ? 'Please wait…' : 'Save password')),
        TextButton(onPressed: () => ref.read(authProvider.notifier).logout(), child: const Text('Sign out')),
      ]);
}
