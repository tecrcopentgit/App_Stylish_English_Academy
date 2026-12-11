import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sea_core/core/app_kind.dart';
import 'package:sea_core/features/authentication/login_screen.dart';

void main() {
  testWidgets('empty form shows validation messages', (tester) async {
    await tester.pumpWidget(ProviderScope(overrides: [appKindProvider.overrideWithValue(AppKind.student)], child: const MaterialApp(home: LoginScreen())));
    await tester.ensureVisible(find.byType(FilledButton));
    await tester.tap(find.byType(FilledButton));
    await tester.pump();
    expect(find.text('Enter your email or phone number'), findsOneWidget);
    expect(find.text('Enter your password'), findsOneWidget);
    expect(find.text('Create an account'), findsOneWidget);
  });

  testWidgets('admin app has no self sign-up', (tester) async {
    await tester.pumpWidget(ProviderScope(overrides: [appKindProvider.overrideWithValue(AppKind.admin)], child: const MaterialApp(home: LoginScreen())));
    await tester.pump();
    expect(find.text('Create an account'), findsNothing);
  });
}
