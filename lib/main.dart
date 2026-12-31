import 'package:material_ui/material_ui.dart';

import 'backend/commands.dart';
import 'backend/system_backend.dart';
import 'models/ostree_models.dart';
import 'state/app_controller.dart';
import 'theme/bazzite_theme.dart';
import 'ui/app_shell.dart';

void main(List<String> args) {
  WidgetsFlutterBinding.ensureInitialized();
  final demoMode = args.contains('--demo');
  final simulateOp = args.contains('--demo-op');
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
      ? DemoSystemBackend(fixtureDir: fixtureDir)
      : RealSystemBackend();

  final controller = AppController(backend: backend);
  controller.initialize().then((_) {
    if (demoMode && simulateOp) {
      // Simulate an active operation with progress so screenshots / tests can
      // inspect the live progress bar and Cancel button.
      controller.operationNotifier.value = const OperationState(
        isRunning: true,
        label: 'Upgrade Bazzite OS deployment',
      );
      controller.progressNotifier.value = const OperationProgress(
        percent: 58,
        label: 'Receiving objects: 148/256 (58%)',
      );
      controller.logNotifier.append(
        LogStream.command,
        '\$ ${OstreeCommands.upgrade.displayCommand}',
        immediate: true,
      );
      controller.logNotifier.append(
        LogStream.stdout,
        'Using rpm-ostree D-Bus (upgrade)',
        immediate: true,
      );
      controller.logNotifier.append(
        LogStream.stdout,
        'Pulling image manifest...',
        immediate: true,
      );
      controller.logNotifier.append(
        LogStream.stdout,
        'Receiving objects: 148/256 (58%) — 312.4 MB (24.8 MB/s)',
        immediate: true,
      );
    }
  });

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
