import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_client.dart';
import '../../core/theme/app_theme.dart';
import '../../widgets/async_view.dart';
import '../../widgets/charts.dart';
import '../../widgets/kit.dart';
import '../../widgets/space.dart';
import 'staff_screens.dart';

/// Admin dashboard: academy numbers, admissions, money and staff performance.
class AdminHome extends ConsumerWidget {
  const AdminHome({super.key, required this.name});

  final String name;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    const path = '/admin/dashboard/';
    const staffPath = '/analytics/staff-overview/';
    return ListView(children: [
      NightPanel(
        height: 250 + MediaQuery.paddingOf(context).top,
        child: Stack(children: [
          const Positioned(right: -30, bottom: -6, child: Planet(size: 170, style: PlanetStyle.violet)),
          const Positioned(right: 120, bottom: 120, child: Rocket(size: 36)),
          Padding(
            padding: EdgeInsets.fromLTRB(22, MediaQuery.paddingOf(context).top + 18, 22, 22),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Hello, ${name.split(' ').first}', style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.w700, fontSize: 16)),
              const Spacer(),
              const Text('Academy\nOverview', style: TextStyle(color: Colors.white, fontSize: 38, height: 1.02, fontWeight: FontWeight.w900, letterSpacing: -1)),
            ]),
          ),
        ]),
      ),
      AsyncView(
        value: ref.watch(jsonProvider(path)),
        onRetry: () => ref.invalidate(jsonProvider(path)),
        builder: (d) {
          final tiles = <(String, String, Color, IconData)>[
            ('Students', '${d['total_students']}', Brand.ink, Icons.groups_rounded),
            ('Staff', '${d['total_staff']}', Brand.teal, Icons.badge_rounded),
            ('New this month', '${d['new_admissions']}', Brand.orange, Icons.person_add_alt_1_rounded),
            ('Present today', '${d['attendance_today']}', Brand.lavender, Icons.fact_check_rounded),
            if (d['monthly_revenue'] != null) ('Income this month', rupees(d['monthly_revenue']), Brand.sun, Icons.trending_up_rounded),
            if (d['monthly_expenses'] != null) ('Spent this month', rupees(d['monthly_expenses']), Brand.coral, Icons.trending_down_rounded),
            if (d['monthly_salary'] != null) ('Salary paid', rupees(d['monthly_salary']), Brand.teal, Icons.account_balance_wallet_rounded),
            if (d['outstanding_fees'] != null) ('Fees due', rupees(d['outstanding_fees']), Brand.coral, Icons.hourglass_bottom_rounded),
          ];
          final trend = List<Map<String, dynamic>>.from(d['admission_trend'] as List);
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Column(children: [
              GridView.count(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisCount: 2,
                childAspectRatio: 1.45,
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                children: [for (final t in tiles) StatTile(t.$1, t.$2, t.$3, icon: t.$4)],
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: SoftCard(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('New admissions by month', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                    const SizedBox(height: 10),
                    BarChartView(
                      labels: [for (final t in trend) (t['month'] as String).split(' ').first],
                      values: [for (final t in trend) numOf(t['admissions'])],
                      color: Brand.coral,
                    ),
                  ]),
                ),
              ),
            ]),
          );
        },
      ),
      const SectionTitle('Staff leaderboard'),
      AsyncView(
        value: ref.watch(jsonProvider(staffPath)),
        onRetry: () => ref.invalidate(jsonProvider(staffPath)),
        builder: (d) {
          final rows = List<Map<String, dynamic>>.from(d['staff'] as List)
            ..sort((a, b) => (b['score'] == null ? -1 : numOf(b['score'])).compareTo(a['score'] == null ? -1 : numOf(a['score'])));
          if (rows.isEmpty) return const Padding(padding: EdgeInsets.symmetric(horizontal: 20), child: Text('No staff yet.'));
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Column(children: [
              for (var i = 0; i < rows.length; i++)
                _LeaderRow(
                  rank: i + 1,
                  name: '${rows[i]['name']}',
                  score: rows[i]['score'] == null ? null : numOf(rows[i]['score']),
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => StaffDetailScreen(id: '${rows[i]['id']}'))),
                ),
              const Padding(
                padding: EdgeInsets.only(top: 4),
                child: Text('Average of evaluations, attendance, tasks and student results where recorded.', style: TextStyle(fontSize: 11)),
              ),
            ]),
          );
        },
      ),
      const SizedBox(height: 24),
    ]);
  }
}

/// One leaderboard line: rank pill, name and a round score. The top three get coloured pills.
class _LeaderRow extends StatelessWidget {
  const _LeaderRow({required this.rank, required this.name, required this.score, required this.onTap});

  final int rank;
  final String name;
  final double? score;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tone = switch (rank) { 1 => Brand.coral, 2 => Colors.white, 3 => Brand.sun, _ => Colors.white };
    final fg = Brand.onTone(tone);
    return FadeSlideIn(
      delay: Duration(milliseconds: 80 * rank),
      child: Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Pressable(
          child: Material(
            color: tone,
            borderRadius: BorderRadius.circular(28),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
                child: Row(children: [
                  Container(
                    width: 44,
                    height: 44,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: fg.withValues(alpha: 0.12), shape: BoxShape.circle),
                    child: Text('#$rank', style: TextStyle(color: fg, fontWeight: FontWeight.w900)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: fg, fontWeight: FontWeight.w800, fontSize: 16))),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22)),
                    child: Text(score == null ? 'New' : '${score!.toStringAsFixed(0)}%', style: const TextStyle(color: Brand.ink, fontWeight: FontWeight.w900)),
                  ),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
