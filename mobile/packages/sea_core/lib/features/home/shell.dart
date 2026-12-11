import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_kind.dart';
import '../../widgets/floating_nav.dart';
import '../alerts/alerts_screen.dart';
import '../attendance/attendance_screen.dart';
import '../authentication/auth_controller.dart';
import '../chat/chat_screen.dart';
import '../courses/courses_screen.dart';
import '../fees/fees_screen.dart';
import '../progress/progress_screen.dart';
import '../settings/settings_screen.dart';
import '../staff_admin/admin_home.dart';
import '../staff_admin/finance_screen.dart';
import '../staff_admin/staff_screens.dart';
import '../staff_work/content_screens.dart';
import '../students/students_screen.dart';
import 'home_screen.dart';

typedef _Tab = (IconData, String, Widget);

/// One app, three experiences. The tabs follow the role so each person only sees their own tools.
/// The server still decides what each screen may show.
class Shell extends ConsumerStatefulWidget {
  const Shell({super.key});

  @override
  ConsumerState<Shell> createState() => _ShellState();
}

class _ShellState extends ConsumerState<Shell> {
  int _index = 0;

  List<_Tab> _tabs(AppUser u, AppKind kind) {
    const settings = (Icons.settings_outlined, 'Settings', SettingsScreen());
    const ai = (Icons.auto_awesome, 'AI', ChatScreen());
    if (u.role == 'student') {
      return [
        (Icons.home_rounded, 'Home', const FamilyHome()),
        (Icons.menu_book_outlined, 'Courses', const CoursesScreen()),
        (Icons.insights_outlined, 'Progress', const ProgressScreen()),
        (Icons.auto_awesome, 'AI Tutor', const ChatScreen()),
        settings,
      ];
    }
    if (u.role == 'parent') {
      return [
        (Icons.home_rounded, 'Home', const FamilyHome()),
        (Icons.insights_outlined, 'Progress', const ProgressScreen()),
        (Icons.payments_outlined, 'Fees', const FeesScreen()),
        (Icons.notifications_none, 'Alerts', const AlertsScreen()),
        settings,
      ];
    }
    final first = u.name.split(' ').first;
    final students = u.can('students.view_all') || u.can('students.view_assigned') || u.can('students.view_basic') || u.can('attendance.mark');
    final marks = u.can('attendance.manage') || u.can('attendance.mark');
    if (kind == AppKind.admin) {
      return [
        (Icons.dashboard_outlined, 'Dashboard', AdminHome(name: first)),
        if (u.can('staff.view') || u.can('staff.manage')) (Icons.badge_outlined, 'Staff', const StaffListScreen()),
        if (students) (Icons.groups_outlined, 'Students', const StudentsScreen(title: 'Students')),
        if (marks) (Icons.fact_check_outlined, 'Attendance', const AttendanceTab()),
        if (u.can('finance.view') || u.can('salary.manage')) (Icons.account_balance_wallet_outlined, 'Finance', const FinanceScreen()),
        (Icons.settings_outlined, 'More', _More(content: u.can('lms.manage'))),
      ];
    }
    return [
      (Icons.home_rounded, 'Home', const StaffHome()),
      if (students) (Icons.groups_outlined, 'Students', const StudentsScreen(title: 'My students')),
      if (marks) (Icons.fact_check_outlined, 'Attendance', const AttendanceTab()),
      if (u.can('lms.manage')) (Icons.video_library_outlined, 'Content', const ContentScreen()),
      if (u.can('finance.view')) (Icons.payments_outlined, 'Fees', const FinanceScreen()),
      ai,
      settings,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authProvider).valueOrNull;
    if (user == null) return const SizedBox.shrink();
    final tabs = _tabs(user, ref.watch(appKindProvider));
    final index = _index.clamp(0, tabs.length - 1);
    return Scaffold(
      body: SafeArea(
        top: false,
        bottom: false,
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 320),
          switchInCurve: Curves.easeOutCubic,
          transitionBuilder: (child, animation) => FadeTransition(
            opacity: animation,
            child: SlideTransition(position: Tween(begin: const Offset(0.04, 0), end: Offset.zero).animate(animation), child: child),
          ),
          child: KeyedSubtree(key: ValueKey(index), child: tabs[index].$3),
        ),
      ),
      bottomNavigationBar: FloatingNav(
        items: [for (final t in tabs) (t.$1, t.$2)],
        index: index,
        onTap: (i) => setState(() => _index = i),
      ),
    );
  }
}

/// Admin "More" tab: settings, AI assistant and course videos in one place.
class _More extends StatelessWidget {
  const _More({required this.content});

  final bool content;

  @override
  Widget build(BuildContext context) => DefaultTabController(
        length: content ? 3 : 2,
        child: SafeArea(bottom: false, child: Column(children: [
          TabBar(tabs: [const Tab(text: 'Settings'), const Tab(text: 'AI assistant'), if (content) const Tab(text: 'Course videos')]),
          Expanded(
            child: TabBarView(children: [
              const SettingsScreen(),
              const ChatScreen(hint: 'Ask about attendance, fees or performance'),
              if (content) const ContentScreen(),
            ]),
          ),
        ])),
      );
}
