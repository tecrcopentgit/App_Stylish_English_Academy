import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'features/authentication/auth_controller.dart';
import 'features/authentication/change_password_screen.dart';
import 'features/authentication/login_screen.dart';
import 'features/authentication/splash_screen.dart';
import 'features/home/shell.dart';
import 'features/profile/link_screen.dart';
import 'features/register/register_screen.dart';

final routerProvider = Provider((ref) {
  final changes = ValueNotifier(0);
  ref.listen(authProvider, (_, __) => changes.value++);
  ref.onDispose(changes.dispose);
  const open = {'/login', '/register', '/forgot'};
  return GoRouter(
    initialLocation: '/splash',
    refreshListenable: changes,
    redirect: (context, state) {
      final auth = ref.read(authProvider);
      final where = state.matchedLocation;
      if (auth.isLoading) return where == '/splash' ? null : '/splash';
      final user = auth.valueOrNull;
      if (user == null) return open.contains(where) ? null : '/login';
      if (user.mustChangePassword) return where == '/change-password' ? null : '/change-password';
      return (open.contains(where) || where == '/splash' || where == '/change-password') ? '/' : null;
    },
    routes: [
      GoRoute(path: '/splash', builder: (_, __) => const SplashScreen()),
      GoRoute(path: '/change-password', builder: (_, __) => const ChangePasswordScreen()),
      GoRoute(path: '/login', builder: (_, __) => const LoginScreen()),
      GoRoute(path: '/register', builder: (_, __) => const RegisterScreen()),
      GoRoute(path: '/forgot', builder: (_, __) => const ForgotScreen()),
      GoRoute(path: '/', builder: (_, __) => const Shell()),
      GoRoute(path: '/link', builder: (_, __) => const LinkScreen()),
    ],
  );
});
