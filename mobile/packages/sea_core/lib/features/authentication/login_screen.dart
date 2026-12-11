import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/app_kind.dart';
import '../../core/config/app_config.dart';
import '../../core/network/api_client.dart';
import '../../core/theme/app_theme.dart';
import '../../widgets/space.dart';
import 'auth_controller.dart';

/// Shared shell for sign-in, register and forgot-password: animated curved header with the logo.
class AuthScaffold extends ConsumerStatefulWidget {
  const AuthScaffold({super.key, required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  ConsumerState<AuthScaffold> createState() => _AuthScaffoldState();
}

class _AuthScaffoldState extends ConsumerState<AuthScaffold> {
  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final kind = ref.watch(appKindProvider);
    return Scaffold(
      body: ListView(padding: EdgeInsets.zero, children: [
        SizedBox(
          height: 300,
          child: NightPanel(
            height: 300,
            child: Stack(children: [
              const Positioned(right: -30, top: 50, child: Planet(size: 170, style: PlanetStyle.earth)),
              const Positioned(left: 40, bottom: 56, child: Rocket(size: 42)),
              Align(
                alignment: Alignment.bottomLeft,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(26, 0, 26, 30),
                  child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Container(
                      padding: const EdgeInsets.all(6),
                      decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                      child: Image.asset('assets/brand/mark.png', package: 'sea_core', height: 44, errorBuilder: (_, __, ___) => Icon(kind.icon, size: 36, color: kind.accent)),
                    ),
                    const SizedBox(height: 12),
                    Text('Stylish English\nAcademy', style: text.headlineMedium?.copyWith(color: Colors.white, fontWeight: FontWeight.w900, height: 1.05)),
                    Text('${kind.label} app', style: const TextStyle(color: Brand.sun, fontWeight: FontWeight.w800)),
                  ]),
                ),
              ),
            ]),
          ),
        ),
        TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: const Duration(milliseconds: 650),
          curve: Curves.easeOutCubic,
          builder: (context, v, child) => Opacity(opacity: v, child: Transform.translate(offset: Offset(0, 26 * (1 - v)), child: child)),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(AppConfig.brand.toUpperCase(), textAlign: TextAlign.center, style: text.labelLarge?.copyWith(fontWeight: FontWeight.w800, letterSpacing: 1)),
              Center(child: Container(margin: const EdgeInsets.only(top: 6), padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5), decoration: BoxDecoration(color: kind.accent, borderRadius: BorderRadius.circular(20)), child: Row(mainAxisSize: MainAxisSize.min, children: [Icon(kind.icon, size: 16, color: Colors.white), const SizedBox(width: 6), Text('${kind.label} app', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800))]))),
              const SizedBox(height: 18),
              Text(widget.title, style: text.headlineLarge?.copyWith(fontWeight: FontWeight.w800)),
              const SizedBox(height: 18),
              ...widget.children,
            ]),
          ),
        ),
      ]),
    );
  }
}

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _form = GlobalKey<FormState>();
  final _identifier = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  bool _hide = true;
  String? _error;

  @override
  void dispose() {
    _identifier.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(authProvider.notifier).login(_identifier.text.trim(), _password.text);
    } catch (e) {
      if (mounted) setState(() => _error = errorMessage(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthScaffold(title: 'Welcome back', children: [
      Form(
        key: _form,
        child: Column(children: [
          TextFormField(
            controller: _identifier,
            decoration: const InputDecoration(labelText: 'Email or phone number', prefixIcon: Icon(Icons.person_outline)),
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.username],
            validator: (v) => (v ?? '').trim().isEmpty ? 'Enter your email or phone number' : null,
          ),
          const SizedBox(height: 14),
          TextFormField(
            controller: _password,
            obscureText: _hide,
            autofillHints: const [AutofillHints.password],
            decoration: InputDecoration(
              labelText: 'Password',
              prefixIcon: const Icon(Icons.lock_outline),
              suffixIcon: IconButton(icon: Icon(_hide ? Icons.visibility_off : Icons.visibility), onPressed: () => setState(() => _hide = !_hide)),
            ),
            validator: (v) => (v ?? '').isEmpty ? 'Enter your password' : null,
            onFieldSubmitted: (_) => _submit(),
          ),
        ]),
      ),
      if (_error != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error, fontWeight: FontWeight.w600))),
      Align(alignment: Alignment.centerRight, child: TextButton(onPressed: () => context.push('/forgot'), child: const Text('Forgot password?'))),
      const SizedBox(height: 4),
      FilledButton(onPressed: _busy ? null : _submit, child: Text(_busy ? 'Please wait…' : 'Sign in')),
      const SizedBox(height: 12),
      if (ref.watch(appKindProvider).canRegister)
        OutlinedButton(
          style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(56), shape: const StadiumBorder()),
          onPressed: () => context.push('/register'),
          child: const Text('Create an account'),
        )
      else
        const Text('Accounts for this app are created by your academy. Ask your administrator if you need one.', textAlign: TextAlign.center, style: TextStyle(fontSize: 12)),
    ]);
  }
}
