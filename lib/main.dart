
import 'package:material_ui/material_ui.dart';

import 'backend/system_backend.dart';
import 'state/app_controller.dart';
import 'theme/bazzite_theme.dart';
import 'ui/app_shell.dart';

void main(List<String> args) {
  final demoMode = args.contains('--demo');
  String? fixtureDir;
  var initialPage = 0;
  String? initialDialog;

  for (final arg in args) {
    if (arg.startsWith('--fixtures=')) {
      fixtureDir = arg.substring('--fixtures='.length);
    } else if (arg.startsWith('--page=')) {
      final pageName = arg.substring('--page='.length).toLowerCase();
      initialPage = switch (pageName) {
        'overview' || '0' => 0,
        'updates' || '1' => 1,
        'rebase' || 'versions' || '2' => 2,
        'packages' || '3' => 3,
        'kargs' || '4' => 4,
        'settings' || '5' => 5,
        'log' || '6' => 6,
        _ => 0,
      };
    } else if (arg.startsWith('--dialog=')) {
      initialDialog = arg.substring('--dialog='.length).toLowerCase();
    }
  }

  final SystemBackend backend = demoMode
      ? DemoSystemBackend(
          fixtureDir: fixtureDir ?? DemoSystemBackend.defaultFixtureDir(),
        )
      : RealSystemBackend();

  final controller = AppController(backend: backend);
  controller.initialize();

  runApp(
    BazziteUpdateManagerApp(
      controller: controller,
      initialPageIndex: initialPage,
      initialDialog: initialDialog,
    ),
  );
}

class BazziteUpdateManagerApp extends StatelessWidget {
  const BazziteUpdateManagerApp({
    super.key,
    required this.controller,
    this.initialPageIndex = 0,
    this.initialDialog,
  });

  final AppController controller;
  final int initialPageIndex;
  final String? initialDialog;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Bazzite Update Manager',
      debugShowCheckedModeBanner: false,
      theme: buildBazziteTheme(),
      home: AppShell(
        controller: controller,
        initialPageIndex: initialPageIndex,
        initialDialog: initialDialog,
      ),
    );
  }
}
