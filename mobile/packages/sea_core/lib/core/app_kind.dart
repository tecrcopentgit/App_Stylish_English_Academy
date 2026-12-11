import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'theme/app_theme.dart';

/// Which of the three apps is running. Each app is installed separately and only lets its own people in.
enum AppKind {
  admin('Admin', 'Run the whole academy', Brand.navy, Icons.admin_panel_settings_outlined),
  staff('Staff', 'Teach, track and support students', Brand.blue, Icons.badge_outlined),
  student('Student', 'Learn, practise and grow', Brand.orange, Icons.school_outlined);

  const AppKind(this.label, this.tagline, this.accent, this.icon);

  final String label;
  final String tagline;
  final Color accent;
  final IconData icon;

  /// Only the student app lets people create their own account.
  bool get canRegister => this == AppKind.student;

  bool accepts({required bool family, required bool admin}) => switch (this) {
        AppKind.admin => admin && !family,
        AppKind.staff => !admin && !family,
        AppKind.student => family,
      };

  String get wrongAppMessage => switch (this) {
        AppKind.admin => 'This app is for administrators. Staff should use the Staff app and students the Student app.',
        AppKind.staff => 'This app is for staff. Administrators should use the Admin app and students the Student app.',
        AppKind.student => 'This app is for students and parents. Staff and administrators have their own apps.',
      };
}

final appKindProvider = Provider<AppKind>((ref) => throw UnimplementedError('Start the app with SeaApp(kind: ...)'));
