import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_client.dart';
import '../../widgets/async_view.dart';
import '../../widgets/kit.dart';
import '../../widgets/page_header.dart';

/// Parents and students waiting for the academy to approve a link.
class RequestsScreen extends ConsumerWidget {
  const RequestsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    const path = '/access-requests/?page_size=50';
    Future<void> decide(String id, bool approve) async {
      try {
        await ref.read(apiProvider).dio.post('/access-requests/$id/decide/', data: {'approve': approve});
        ref.invalidate(jsonProvider(path));
      } catch (e) {
        if (context.mounted) toast(context, errorMessage(e));
      }
    }

    return Column(children: [
      const PageHeader('Requests', subtitle: 'Approve parent and student links'),
      Expanded(
        child: AsyncView(
          value: ref.watch(jsonProvider(path)),
          onRetry: () => ref.invalidate(jsonProvider(path)),
          builder: (data) {
            final rows = rowsOf(data);
            if (rows.isEmpty) return const Center(child: Text('No requests.'));
            return ListView.separated(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
              itemCount: rows.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (context, i) {
                final r = rows[i];
                final pending = r['state'] == 'pending';
                return SoftCard(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${r['user_label']}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                    Text('Student ID ${r['student_code']}  ·  ${r['relation']}  ·  ${r['state']}'),
                    if (pending)
                      Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: Row(children: [
                          Expanded(child: FilledButton(onPressed: () => decide('${r['id']}', true), child: const Text('Approve'))),
                          const SizedBox(width: 10),
                          Expanded(child: OutlinedButton(style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(56), shape: const StadiumBorder()), onPressed: () => decide('${r['id']}', false), child: const Text('Reject'))),
                        ]),
                      ),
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
