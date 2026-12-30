import 'package:bazzite_ostree_manager/backend/system_backend.dart';
import 'package:bazzite_ostree_manager/main.dart';
import 'package:bazzite_ostree_manager/state/app_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const fixtureDir = 'test/fixtures';

  Future<AppController> makeController() async {
    final backend = DemoSystemBackend(fixtureDir: fixtureDir);
    final controller = AppController(backend: backend);
    // Load only status + kargs + timers — skip heavy diff parse for smoke speed.
    await controller.refreshStatus();
    await controller.refreshKargs();
    await controller.refreshTimers();
    await controller.refreshRegistryTags();
    return controller;
  }

  Future<void> pumpPage(
    WidgetTester tester, {
    required int pageIndex,
    Size size = const Size(1280, 800),
  }) async {
    final controller = await makeController();
    await tester.binding.setSurfaceSize(size);
    addTearDown(() async {
      await tester.binding.setSurfaceSize(null);
      controller.dispose();
    });

    await tester.pumpWidget(
      BazziteUpdateManagerApp(
        controller: controller,
        initialPageIndex: pageIndex,
      ),
    );
    // Single frame only — avoid pumpAndSettle (unbounded shimmer/animations).
    await tester.pump();
  }

  testWidgets('Overview page pumps at 1280x800', (tester) async {
    await pumpPage(tester, pageIndex: 0);
    expect(find.text('Overview'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Updates page pumps at 1280x800', (tester) async {
    await pumpPage(tester, pageIndex: 1);
    expect(find.text('Updates'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Rebase page pumps at 1280x800', (tester) async {
    await pumpPage(tester, pageIndex: 2);
    expect(find.text('Rebase / Versions'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Packages page pumps at 1280x800', (tester) async {
    await pumpPage(tester, pageIndex: 3);
    expect(find.text('Packages'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Kernel Args page pumps at 1280x800', (tester) async {
    await pumpPage(tester, pageIndex: 4);
    expect(find.text('Kernel Args'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Settings page pumps at 1280x800', (tester) async {
    await pumpPage(tester, pageIndex: 5);
    expect(find.text('Settings'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Log page pumps at 1280x800', (tester) async {
    await pumpPage(tester, pageIndex: 6);
    expect(find.text('Log'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Overview pumps at 1920x1080', (tester) async {
    await pumpPage(tester, pageIndex: 0, size: const Size(1920, 1080));
    expect(find.text('Overview'), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}
