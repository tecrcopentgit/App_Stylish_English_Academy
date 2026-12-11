
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/app_kind.dart';
import 'core/config/app_config.dart';
import 'core/theme/app_theme.dart';
import 'router.dart';

export 'core/app_kind.dart' show AppKind;

/// The one widget each app runs: `runApp(const SeaApp(kind: AppKind.admin))`.
class SeaApp extends StatelessWidget {
  const SeaApp({super.key, required this.kind});

  final AppKind kind;

  @override
  Widget build(BuildContext context) => ProviderScope(
        overrides: [appKindProvider.overrideWithValue(kind)],
        child: _Root(kind: kind),
      );
}

class _Root extends ConsumerWidget {
  const _Root({required this.kind});

  final AppKind kind;

  @override
  Widget build(BuildContext context, WidgetRef ref) => MaterialApp.router(
        title: '${AppConfig.brand} ${kind.label}',
        debugShowCheckedModeBanner: false,
        theme: appTheme(Brightness.light),
        darkTheme: appTheme(Brightness.dark),
        routerConfig: ref.watch(routerProvider),
      );
}
