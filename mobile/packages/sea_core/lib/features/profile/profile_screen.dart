import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../widgets/kit.dart';
import '../../widgets/page_header.dart';
import '../authentication/auth_controller.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authProvider).valueOrNull;
    if (user == null) return const SizedBox.shrink();
    return ListView(children: [
      const PageHeader('Profile'),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Column(children: [
          SoftCard(
            child: Row(children: [
              Initial(user.name, size: 60),
              const SizedBox(width: 16),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(user.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
                Text(user.roleName ?? 'No role assigned'),
              ])),
            ]),
          ),
          if (user.isFamily) ...[
            const SizedBox(height: 12),
            SoftCard(
              onTap: () => context.push('/link'),
              child: const Row(children: [Icon(Icons.link), SizedBox(width: 14), Expanded(child: Text('Link a student', style: TextStyle(fontWeight: FontWeight.w700))), Icon(Icons.chevron_right)]),
            ),
          ],
          const SizedBox(height: 24),
          FilledButton(onPressed: () => ref.read(authProvider.notifier).logout(), child: const Text('Sign out')),
        ]),
      ),
    ]);
  }
}
