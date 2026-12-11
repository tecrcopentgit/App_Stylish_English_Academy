import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_client.dart';
import '../../core/theme/app_theme.dart';
import '../../widgets/async_view.dart';
import '../../widgets/kit.dart';
import '../../widgets/page_header.dart';

double _num(dynamic v) => double.tryParse('$v') ?? 0;

class FeesScreen extends ConsumerWidget {
  const FeesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    const path = '/invoices/?page_size=100';
    return Column(children: [
      const PageHeader('Fees', subtitle: 'What is paid and what is due'),
      Expanded(
        child: AsyncView(
          value: ref.watch(jsonProvider(path)),
          onRetry: () => ref.invalidate(jsonProvider(path)),
          builder: (data) {
            final rows = rowsOf(data).where((r) => r['cancelled'] != true).toList();
            final total = rows.fold<double>(0, (s, r) => s + _num(r['amount']) - _num(r['discount']));
            final paid = rows.fold<double>(0, (s, r) => s + _num(r['paid']));
            final due = rows.fold<double>(0, (s, r) => s + _num(r['balance']));
            return ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 24), children: [
              SizedBox(
                height: 110,
                child: Row(children: [
                  Expanded(child: StatTile('Total', 'Rs.${total.toStringAsFixed(0)}', Brand.navy)),
                  const SizedBox(width: 10),
                  Expanded(child: StatTile('Paid', 'Rs.${paid.toStringAsFixed(0)}', Brand.blue)),
                  const SizedBox(width: 10),
                  Expanded(child: StatTile('Due', 'Rs.${due.toStringAsFixed(0)}', Brand.orange)),
                ]),
              ),
              const SectionTitle('Invoices'),
              if (rows.isEmpty) const Text('No fees have been raised.'),
              for (final r in rows)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: SoftCard(
                    child: Row(children: [
                      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('${r['title']}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                        Text('${r['student_label']}  ·  due ${r['due_date']}'),
                      ])),
                      Text(_num(r['balance']) > 0 ? 'Rs.${r['balance']}' : 'Paid', style: TextStyle(fontWeight: FontWeight.w800, color: _num(r['balance']) > 0 ? Brand.orange : Brand.blue)),
                    ]),
                  ),
                ),
              const SizedBox(height: 8),
              const Text('To pay online, sign in on the academy website. Receipts are available there too.', style: TextStyle(fontSize: 12)),
            ]);
          },
        ),
      ),
    ]);
  }
}
