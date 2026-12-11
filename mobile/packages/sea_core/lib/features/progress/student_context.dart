import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/network/api_client.dart';
import '../../widgets/async_view.dart';
import '../../widgets/kit.dart';

final selectedStudentProvider = StateProvider<int>((ref) => 0);

/// Loads the students linked to this account and shows a picker when there are several.
class WithStudent extends ConsumerWidget {
  const WithStudent({super.key, required this.builder, this.shrink = false});

  /// True when placed inside a scrolling list: the child then sizes itself instead of filling the space.
  final bool shrink;

  final Widget Function(String id, String name) builder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    const path = '/students/?page_size=20';
    return AsyncView(
      value: ref.watch(jsonProvider(path)),
      onRetry: () => ref.invalidate(jsonProvider(path)),
      builder: (data) {
        final rows = rowsOf(data);
        if (rows.isEmpty) return const LinkPrompt();
        final index = ref.watch(selectedStudentProvider).clamp(0, rows.length - 1);
        final row = rows[index];
        return Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: shrink ? MainAxisSize.min : MainAxisSize.max, children: [
          if (rows.length > 1)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: ChipRow(
                labels: [for (final r in rows) (r['full_name'] as String).split(' ').first],
                selected: index,
                onSelected: (i) => ref.read(selectedStudentProvider.notifier).state = i,
              ),
            ),
          if (shrink) builder(row['id'] as String, row['full_name'] as String) else Expanded(child: builder(row['id'] as String, row['full_name'] as String)),
        ]);
      },
    );
  }
}

class LinkPrompt extends StatelessWidget {
  const LinkPrompt({super.key});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(20),
        child: SoftCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('No student linked yet', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
            const SizedBox(height: 6),
            const Text('Enter the student ID the academy gave you. Records appear after the academy approves.'),
            const SizedBox(height: 14),
            FilledButton(onPressed: () => context.push('/link'), child: const Text('Link a student')),
          ]),
        ),
      );
}
