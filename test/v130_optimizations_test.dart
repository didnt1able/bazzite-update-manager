import 'dart:convert';
import 'dart:io';

import 'package:bazzite_ostree_manager/backend/commands.dart';
import 'package:bazzite_ostree_manager/backend/rpm_ostree_dbus.dart';
import 'package:bazzite_ostree_manager/backend/system_backend.dart';
import 'package:bazzite_ostree_manager/models/ostree_models.dart';
import 'package:bazzite_ostree_manager/state/app_controller.dart';
import 'package:dbus/dbus.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('P1: stripBaseCommitMeta & status signature', () {
    test('strips base-commit-meta while preserving all parsed fields', () {
      final raw =
          File('test/fixtures/rpmostree-status.json').readAsStringSync();
      final stripped = OstreeStatus.stripBaseCommitMeta(raw);

      expect(stripped.length, lessThan(raw.length ~/ 20));
      expect(stripped.contains('"ostree.manifest"'), isFalse);

      final full =
          OstreeStatus.fromJson(jsonDecode(raw) as Map<String, dynamic>);
      final fast = OstreeStatus.fromJsonString(raw);

      expect(fast.deployments.length, full.deployments.length);
      expect(fast.signature, full.signature);
      for (var i = 0; i < full.deployments.length; i++) {
        expect(fast.deployments[i].id, full.deployments[i].id);
        expect(fast.deployments[i].checksum, full.deployments[i].checksum);
        expect(fast.deployments[i].version, full.deployments[i].version);
        expect(fast.deployments[i].booted, full.deployments[i].booted);
        expect(fast.deployments[i].pinned, full.deployments[i].pinned);
        expect(
          fast.deployments[i].containerImageReference,
          full.deployments[i].containerImageReference,
        );
      }
    });

    test('CachedUpdate helpers detect update newer than booted checksum', () {
      final dep = OstreeDeployment(
        index: 0,
        id: 'bazzite-booted',
        osname: 'default',
        checksum: 'aaa111',
        version: '43.20261228.0',
        timestamp: DateTime.utc(2026, 12, 28),
        booted: true,
        staged: false,
        pinned: false,
        unlocked: 'none',
        regenerateInitramfs: false,
        serial: 0,
        containerImageReference: 'ostree-image-signed:docker://ghcr.io/ublue-os/bazzite:stable',
        containerImageReferenceDigest: 'sha256:abc',
        requestedPackages: [],
        packages: [],
        requestedLocalPackages: [],
        requestedBaseRemovals: [],
        baseRemovals: [],
        requestedBaseLocalReplacements: [],
        baseLocalReplacements: [],
        baseRemoteReplacements: {},
        requestedLocalFileoverridePackages: [],
      );

      final withUpdate = OstreeStatus(
        deployments: [dep],
        cachedUpdate: const {
          'version': '43.20261230.1',
          'checksum': 'bbb222',
          'timestamp': 1798617600,
        },
      );
      expect(withUpdate.hasCachedUpdate, isTrue);
      expect(withUpdate.cachedUpdateVersion, '43.20261230.1');
      expect(withUpdate.cachedUpdateTimestamp, isNotNull);

      final sameAsBooted = OstreeStatus(
        deployments: [dep],
        cachedUpdate: const {
          'version': '43.20261228.0',
          'checksum': 'aaa111',
        },
      );
      expect(sameAsBooted.hasCachedUpdate, isFalse);
    });
  });

  group('A1/A2: D-Bus value mapping and action routing', () {
    test('maps Deployments aa{sv}, ActiveTransaction, CachedUpdate and skips base-commit-meta', () {
      final depDict = DBusDict.stringVariant({
        'id': const DBusString('default-abc123.0'),
        'osname': const DBusString('default'),
        'checksum': const DBusString('abc123def456'),
        'version': const DBusString('43.20261229.1'),
        'timestamp': const DBusUint64(1798531200),
        'booted': const DBusBoolean(true),
        'staged': const DBusBoolean(false),
        'pinned': const DBusBoolean(true),
        'serial': const DBusInt32(0),
        'container-image-reference': const DBusString(
          'ostree-image-signed:docker://ghcr.io/ublue-os/bazzite-nvidia:stable',
        ),
        'container-image-reference-digest': const DBusString('sha256:deadbeef'),
        'requested-packages': DBusArray.string(['htop', 'tmux']),
        // Huge blob that must be skipped without error
        'base-commit-meta': DBusDict.stringVariant({
          'ostree.manifest': const DBusString('huge-blob-ignored'),
        }),
      });

      final deploymentsVal = DBusArray(DBusSignature('a{sv}'), [depDict]);
      final activeTx = DBusStruct([
        const DBusString('Upgrade'),
        const DBusString(':1.42'),
        const DBusString('/org/projectatomic/rpmostree1/default'),
      ]);
      final cachedUpdate = DBusDict.stringVariant({
        'version': const DBusString('43.20261230.0'),
        'checksum': const DBusString('fff999'),
        'timestamp': const DBusUint64(1798617600),
      });

      final status = RpmOstreeDbusMapper.statusFromDbus(
        deploymentsValue: deploymentsVal,
        activeTransactionValue: activeTx,
        cachedUpdateValue: cachedUpdate,
      );

      expect(status.deployments.length, 1);
      expect(status.transaction, 'Upgrade');
      expect(status.isBusy, isTrue);
      expect(status.hasCachedUpdate, isTrue);
      expect(status.cachedUpdateVersion, '43.20261230.0');

      final d = status.deployments.first;
      expect(d.id, 'default-abc123.0');
      expect(d.booted, isTrue);
      expect(d.pinned, isTrue);
      expect(d.requestedPackages, ['htop', 'tmux']);
      expect(d.repository, 'ublue-os/bazzite-nvidia');
      expect(d.tag, 'stable');
    });

    test('routes wheel-passwordless ops to D-Bus and keeps pin/rebase/kargs on CLI', () {
      expect(
        RpmOstreeDbusMapper.resolveAction(OstreeCommands.upgrade)?.method,
        RpmOstreeDbusMethod.upgrade,
      );
      expect(
        RpmOstreeDbusMapper.resolveAction(OstreeCommands.rollback)?.method,
        RpmOstreeDbusMethod.rollback,
      );
      expect(
        RpmOstreeDbusMapper.resolveAction(OstreeCommands.refreshMd)?.method,
        RpmOstreeDbusMethod.refreshMd,
      );
      final cleanup = RpmOstreeDbusMapper.resolveAction(OstreeCommands.cleanupPending);
      expect(cleanup?.method, RpmOstreeDbusMethod.cleanup);
      expect(cleanup?.cleanupElements, ['pending']);

      final pkgAdd = RpmOstreeDbusMapper.resolveAction(
        OstreeCommands.installPackages(['htop']),
      );
      expect(pkgAdd?.method, RpmOstreeDbusMethod.pkgChange);
      expect(pkgAdd?.packagesAdded, ['htop']);

      final pkgRm = RpmOstreeDbusMapper.resolveAction(
        OstreeCommands.uninstallPackages(['htop']),
      );
      expect(pkgRm?.method, RpmOstreeDbusMethod.pkgChange);
      expect(pkgRm?.packagesRemoved, ['htop']);

      // CLI-only operations
      expect(RpmOstreeDbusMapper.resolveAction(OstreeCommands.pin(0)), isNull);
      expect(RpmOstreeDbusMapper.resolveAction(OstreeCommands.rebase('ostree-image-signed:docker://ghcr.io/ublue-os/bazzite-nvidia:stable')), isNull);
      expect(RpmOstreeDbusMapper.resolveAction(OstreeCommands.appendKarg('quiet')), isNull);
      expect(RpmOstreeDbusMapper.resolveAction(OstreeCommands.checkUpdates(preview: true)), isNull);
      expect(RpmOstreeDbusMapper.resolveAction(OstreeCommands.uupdManualService), isNull);
    });

    test('RealSystemBackend reports CLI label when D-Bus is disabled', () {
      final backend = RealSystemBackend(enableDbus: false);
      expect(backend.activeBackendLabel, 'CLI (rpm-ostree)');
    });
  });

  group('P2/P4/R4: systemctl show parser, CR progress splitter, exit codes', () {
    test('parses single batched systemctl show output for both timers', () {
      const sample = '''
Id=uupd.timer
LoadState=loaded
UnitFileState=enabled
ActiveState=active
NextElapseUSecRealtime=Wed 2026-12-30 23:00:00 EST

Id=rpm-ostreed-automatic.timer
LoadState=loaded
UnitFileState=disabled
ActiveState=inactive
NextElapseUSecRealtime=n/a
''';
      final timers = OstreeCommands.parseSystemctlShowTimers(sample);
      expect(timers.length, 2);
      expect(timers[0].unitName, 'uupd.timer');
      expect(timers[0].exists, isTrue);
      expect(timers[0].enabled, isTrue);
      expect(timers[0].active, isTrue);
      expect(timers[0].nextRun, 'Wed 2026-12-30 23:00:00 EST');

      expect(timers[1].unitName, 'rpm-ostreed-automatic.timer');
      expect(timers[1].exists, isTrue);
      expect(timers[1].enabled, isFalse);
      expect(timers[1].active, isFalse);
      expect(timers[1].nextRun, isNull);
    });

    test('LineProgressSplitter collapses carriage-return progress redraws', () {
      final splitter = LineProgressSplitter();
      final a = splitter.add('Starting...\nDownloading 10%\rDownloading 50%\rDownloading 100%\nDone');
      final b = splitter.flush();
      final all = [...a, ...b];

      expect(all.length, 5);
      expect(all[0], (line: 'Starting...', replaceLast: false));
      expect(all[1], (line: 'Downloading 10%', replaceLast: false));
      expect(all[2], (line: 'Downloading 50%', replaceLast: true));
      expect(all[3], (line: 'Downloading 100%', replaceLast: true));
      expect(all[4], (line: 'Done', replaceLast: false));
    });

    test('maps exit codes 126, 127, and cancellation cleanly', () {
      expect(OstreeCommands.formatExitCodeError(126), 'Authentication dismissed');
      expect(OstreeCommands.formatExitCodeError(127), 'Not authorized or command could not run');
      expect(
        OstreeCommands.formatExitCodeError(130, wasCancelled: true),
        'Operation cancelled',
      );
      expect(
        OstreeCommands.formatExitCodeError(1, lastStderr: 'boom'),
        'boom',
      );
    });
  });

  group('P2/P3/R2: AppController lazy loading, log throttling & cancellation', () {
    test('initialize skips diff and GHCR tags until lazily requested', () async {
      final backend = DemoSystemBackend(fixtureDir: 'test/fixtures');
      final controller = AppController(backend: backend);
      addTearDown(controller.dispose);

      await controller.initialize();
      expect(controller.status, isNotNull);
      expect(controller.kargs, isNotEmpty);
      expect(controller.timers, isNotEmpty);
      expect(controller.uupdStatus.available, isTrue);
      // Lazily loaded: still empty right after initialize()
      expect(controller.diffEntries, isEmpty);
      expect(controller.ghcrTags, isEmpty);

      await controller.ensureDiffLoaded();
      expect(controller.diffEntries, isNotEmpty);

      await controller.ensureRegistryTagsLoaded();
      expect(controller.ghcrTags, isNotEmpty);
    });

    test('LogNotifier replaces last line when replaceLast is true', () {
      final log = LogNotifier();
      addTearDown(log.dispose);
      log.append(LogStream.stdout, 'Progress 10%', immediate: true);
      log.append(LogStream.stdout, 'Progress 50%', replaceLast: true, immediate: true);
      log.append(LogStream.stdout, 'Progress 100%', replaceLast: true, immediate: true);
      expect(log.entries.length, 1);
      expect(log.entries.first.text, 'Progress 100%');
    });

    test('cancelOperation cancels running demo operation', () async {
      final backend = DemoSystemBackend(fixtureDir: 'test/fixtures');
      final controller = AppController(backend: backend);
      addTearDown(controller.dispose);

      final fut = controller.executeOperation(OstreeCommands.upgrade);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(controller.isRunningOperation, isTrue);
      await controller.cancelOperation();
      final ok = await fut;
      expect(ok, isFalse);
      expect(controller.lastOperationError, 'Operation cancelled');
    });
  });
}
