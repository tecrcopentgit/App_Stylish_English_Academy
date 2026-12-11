import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_client.dart';
import '../../core/theme/app_theme.dart';
import '../../widgets/async_view.dart';
import '../../widgets/kit.dart';
import '../../widgets/page_header.dart';

class AlertsScreen extends ConsumerWidget {
  const AlertsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    const path = '/notifications/?page_size=50';
    return Column(children: [
      const PageHeader('Alerts', subtitle: 'Attendance, results, fees and news'),
      Expanded(
        child: AsyncView(
          value: ref.watch(jsonProvider(path)),
          onRetry: () => ref.invalidate(jsonProvider(path)),
          builder: (data) {
            final rows = rowsOf(data);
            if (rows.isEmpty) return const Center(child: Text('Nothing new.'));
            return ListView.separated(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
              itemCount: rows.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (context, i) {
                final r = rows[i];
                final unread = r['read_at'] == null;
                return SoftCard(
                  onTap: unread
                      ? () async {
                          await ref.read(apiProvider).dio.post('/notifications/${r['id']}/read/');
                          ref.invalidate(jsonProvider(path));
                        }
                      : null,
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Icon(Icons.circle, size: 12, color: unread ? Brand.orange : Colors.transparent),
                    const SizedBox(width: 12),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('${r['title']}', style: const TextStyle(fontWeight: FontWeight.w800)),
                      Text('${r['body']}'),
                    ])),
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
