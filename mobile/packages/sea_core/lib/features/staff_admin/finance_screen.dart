import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/act.dart';
import '../../core/network/api_client.dart';
import '../../core/theme/app_theme.dart';
import '../../widgets/async_view.dart';
import '../../widgets/charts.dart';
import '../../widgets/kit.dart';
import '../../widgets/page_header.dart';
import '../authentication/auth_controller.dart';

/// Money in and out: fee income, spending, salaries and outstanding fees.
class FinanceScreen extends ConsumerWidget {
  const FinanceScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authProvider).valueOrNull;
    final tabs = <(String, Widget)>[
      if (user?.can('finance.view') ?? false) ('Summary', const _Summary()),
      if (user?.can('salary.manage') ?? false) ('Salaries', const _Salaries()),
      if (user?.can('finance.view') ?? false) ('Fees', const _Fees()),
    ];
    if (tabs.isEmpty) return const Center(child: Text('You do not have access to finance.'));
    return DefaultTabController(
      length: tabs.length,
      child: Column(children: [
        const PageHeader('Finance', subtitle: 'Fees, spending and salaries'),
        TabBar(isScrollable: false, tabs: [for (final t in tabs) Tab(text: t.$1)]),
        Expanded(child: TabBarView(children: [for (final t in tabs) t.$2])),
      ]),
    );
  }
}

class _Summary extends ConsumerWidget {
  const _Summary();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    const path = '/finance/summary/';
    return AsyncView(
      value: ref.watch(jsonProvider(path)),
      onRetry: () => ref.invalidate(jsonProvider(path)),
      builder: (d) {
        final cats = Map<String, dynamic>.from(d['expense_categories'] as Map);
        return ListView(padding: const EdgeInsets.all(20), children: [
          GridView.count(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisCount: 2,
            childAspectRatio: 1.45,
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            children: [
              StatTile('Fees collected (after refunds)', rupees(d['fees_collected']), Brand.blue),
              StatTile('Total income', rupees(d['income']), Brand.navy),
              StatTile('Total spent', rupees(d['expenses']), Brand.orange),
              StatTile('Salary spent', rupees(d['salary']), Brand.plum),
              StatTile('Net', rupees(d['net']), Brand.sun),
              StatTile('Fees still due', rupees(d['outstanding']), Brand.orange),
            ],
          ),
          const SectionTitle('Where the money went'),
          SoftCard(child: BarChartView(labels: cats.keys.toList(), values: [for (final v in cats.values) numOf(v)], color: Brand.plum)),
          const SizedBox(height: 12),
          const Text('All time. Refunds are taken off fee income.', style: TextStyle(fontSize: 11)),
        ]);
      },
    );
  }
}

class _Salaries extends ConsumerStatefulWidget {
  const _Salaries();

  @override
  ConsumerState<_Salaries> createState() => _SalariesState();
}

class _SalariesState extends ConsumerState<_Salaries> {
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month, 1);

  String get _first => isoDate(_month);

  @override
  Widget build(BuildContext context) {
    final path = '/salaries/?month=$_first&page_size=100';
    const names = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
        child: Row(children: [
          IconButton(onPressed: () => setState(() => _month = DateTime(_month.year, _month.month - 1, 1)), icon: const Icon(Icons.chevron_left)),
          Expanded(child: Center(child: Text('${names[_month.month - 1]} ${_month.year}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)))),
          IconButton(onPressed: () => setState(() => _month = DateTime(_month.year, _month.month + 1, 1)), icon: const Icon(Icons.chevron_right)),
        ]),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: OutlinedButton.icon(
          style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48), shape: const StadiumBorder()),
          onPressed: () async {
            if ((await act(context, ref, (d) => d.post('/salaries/generate/', data: {'month': _first}))) != null) ref.invalidate(jsonProvider(path));
          },
          icon: const Icon(Icons.auto_awesome),
          label: const Text('Prepare salaries from monthly pay'),
        ),
      ),
      Expanded(
        child: AsyncView(
          value: ref.watch(jsonProvider(path)),
          onRetry: () => ref.invalidate(jsonProvider(path)),
          builder: (data) {
            final rows = rowsOf(data);
            final total = rows.fold<double>(0, (s, r) => s + numOf(r['net']));
            final paid = rows.where((r) => r['paid_on'] != null).fold<double>(0, (s, r) => s + numOf(r['net']));
            if (rows.isEmpty) return const Center(child: Padding(padding: EdgeInsets.all(24), child: Text('No salaries for this month yet. Set each person’s monthly salary on their profile, then prepare.', textAlign: TextAlign.center)));
            return ListView(padding: const EdgeInsets.fromLTRB(20, 12, 20, 24), children: [
              SizedBox(
                height: 100,
                child: Row(children: [
                  Expanded(child: StatTile('This month', rupees(total), Brand.navy)),
                  const SizedBox(width: 10),
                  Expanded(child: StatTile('Paid', rupees(paid), Brand.blue)),
                  const SizedBox(width: 10),
                  Expanded(child: StatTile('To pay', rupees(total - paid), Brand.orange)),
                ]),
              ),
              const SizedBox(height: 12),
              for (final r in rows)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: SoftCard(
                    child: Row(children: [
                      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('${r['staff_label']}', style: const TextStyle(fontWeight: FontWeight.w800)),
                        Text('Basic ${rupees(r['basic'])}  ·  Net ${rupees(r['net'])}'),
                      ])),
                      r['paid_on'] != null
                          ? Chip(label: Text('Paid ${r['paid_on']}'), visualDensity: VisualDensity.compact)
                          : FilledButton(
                              style: FilledButton.styleFrom(minimumSize: const Size(80, 42)),
                              onPressed: () async {
                                if (!await confirm(context, 'Pay ${r['staff_label']}?', 'Marks ${rupees(r['net'])} as paid and records it as an expense.')) return;
                                if (!context.mounted) return;
                                if ((await act(context, ref, (d) => d.post('/salaries/${r['id']}/pay/', data: {}))) != null) ref.invalidate(jsonProvider(path));
                              },
                              child: const Text('Pay'),
                            ),
                    ]),
                  ),
                ),
            ]);
          },
        ),
      ),
    ]);
  }
}

class _Fees extends ConsumerWidget {
  const _Fees();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    const path = '/invoices/?cancelled=false&page_size=100';
    return AsyncView(
      value: ref.watch(jsonProvider(path)),
      onRetry: () => ref.invalidate(jsonProvider(path)),
      builder: (data) {
        final rows = rowsOf(data).where((r) => numOf(r['balance']) > 0).toList();
        if (rows.isEmpty) return const Center(child: Text('No fees are due.'));
        return ListView.separated(
          padding: const EdgeInsets.all(20),
          itemCount: rows.length,
          separatorBuilder: (_, __) => const SizedBox(height: 10),
          itemBuilder: (context, i) => FeeCard(invoice: rows[i], onChanged: () => ref.invalidate(jsonProvider(path))),
        );
      },
    );
  }
}

/// One invoice with a "Record payment" button for people who manage finance.
class FeeCard extends ConsumerWidget {
  const FeeCard({super.key, required this.invoice, required this.onChanged});

  final Map<String, dynamic> invoice;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final can = ref.watch(authProvider).valueOrNull?.can('finance.manage') ?? false;
    final due = numOf(invoice['balance']);
    return SoftCard(
      child: Row(children: [
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${invoice['student_label']}', style: const TextStyle(fontWeight: FontWeight.w800)),
          Text('${invoice['title']}  ·  due ${invoice['due_date']}'),
          Text(due > 0 ? 'Balance ${rupees(due)} of ${rupees(numOf(invoice['amount']) - numOf(invoice['discount']))}' : 'Paid in full', style: TextStyle(color: due > 0 ? Brand.orange : Brand.blue, fontWeight: FontWeight.w700)),
        ])),
        if (can && due > 0)
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(90, 42)),
            onPressed: () async {
              final amount = await askText(context, 'Amount received (Rs.)', initial: due.toStringAsFixed(0), type: TextInputType.number);
              if (amount == null || !context.mounted) return;
              final reply = await act(context, ref, (d) => d.post('/payments/', data: {'invoice': invoice['id'], 'amount': amount, 'method': 'cash'}), done: 'Payment recorded.');
              if (reply != null) onChanged();
            },
            child: const Text('Record'),
          ),
      ]),
    );
  }
}
