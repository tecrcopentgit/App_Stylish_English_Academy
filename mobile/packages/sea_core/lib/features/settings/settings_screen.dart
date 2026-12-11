import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/network/act.dart';
import '../../widgets/kit.dart';
import '../../widgets/page_header.dart';
import '../admin/admin_screens.dart';
import '../alerts/alerts_screen.dart';
import '../authentication/auth_controller.dart';

/// Account, preferences and the extra tools each kind of user has.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  Widget _item(BuildContext context, IconData icon, String text, VoidCallback onTap) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: SoftCard(onTap: onTap, child: Row(children: [Icon(icon), const SizedBox(width: 14), Expanded(child: Text(text, style: const TextStyle(fontWeight: FontWeight.w700))), const Icon(Icons.chevron_right)])),
      );

  Widget _page(String title, Widget body) => Scaffold(appBar: AppBar(title: Text(title)), body: SafeArea(child: body));

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authProvider).valueOrNull;
    if (user == null) return const SizedBox.shrink();
    void open(String title, Widget body) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => _page(title, body)));
    return ListView(children: [
      const PageHeader('Settings'),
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
          const SizedBox(height: 14),
          if (user.isFamily) _item(context, Icons.link, 'Link a student', () => context.push('/link')),
          if (!user.isFamily && (user.can('parents.manage') || user.can('students.manage')))
            _item(context, Icons.how_to_reg_outlined, 'Parent and student requests', () => open('Requests', const RequestsScreen())),
          _item(context, Icons.notifications_none, 'Alerts', () => open('Alerts', const AlertsScreen())),
          _item(context, Icons.lock_outline, 'Change password', () async {
            final current = await askText(context, 'Current password', obscure: true);
            if (current == null || !context.mounted) return;
            final next = await askText(context, 'New password (10+ characters)', obscure: true);
            if (next == null || !context.mounted) return;
            final ok = await act(context, ref, (d) => d.post('/accounts/change-password/', data: {'current': current, 'password': next}));
            if (ok != null) await ref.read(authProvider.notifier).logout();
          }),
          const SizedBox(height: 14),
          FilledButton(onPressed: () => ref.read(authProvider.notifier).logout(), child: const Text('Sign out')),
          const SizedBox(height: 24),
        ]),
      ),
    ]);
  }
}
