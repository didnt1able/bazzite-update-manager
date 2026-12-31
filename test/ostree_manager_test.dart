import 'dart:io';

import 'package:bazzite_ostree_manager/backend/commands.dart';
import 'package:bazzite_ostree_manager/models/ostree_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const fixtureDir = 'test/fixtures';

  group('Real Bazzite fixture parsing', () {
    test('parses rpmostree-status.json with 4 deployments and exact flags', () {
      final raw = File('$fixtureDir/rpmostree-status.json').readAsStringSync();
      final status = OstreeStatus.fromJsonString(raw);

      expect(status.daemonState, 'idle');
      expect(status.isBusy, isFalse);
      expect(status.deployments.length, 4);

      // Deployment 0: staged unstable-45.20261221
      final d0 = status.deployments[0];
      expect(d0.index, 0);
      expect(d0.version, 'unstable-45.20261221');
      expect(d0.staged, isTrue);
      expect(d0.booted, isFalse);
      expect(d0.pinned, isFalse);
      expect(
        d0.containerImageReference,
        'ostree-image-signed:docker://ghcr.io/ublue-os/bazzite-nvidia:unstable',
      );
      expect(d0.transport, 'ostree-image-signed:docker://');
      expect(d0.registry, 'ghcr.io');
      expect(d0.repository, 'ublue-os/bazzite-nvidia');
      expect(d0.imageName, 'bazzite-nvidia');
      expect(d0.tag, 'unstable');
      expect(d0.shortDigest, '738c55e76f5d');
      expect(d0.layeredPackages, isEmpty);

      // Deployment 1: booted + pinned unstable-45.20261118
      final d1 = status.deployments[1];
      expect(d1.index, 1);
      expect(d1.version, 'unstable-45.20261118');
      expect(d1.booted, isTrue);
      expect(d1.staged, isFalse);
      expect(d1.pinned, isTrue);
      expect(d1.tag, 'unstable');
      expect(status.bootedDeployment?.checksum, d1.checksum);
      expect(status.stagedDeployment?.checksum, d0.checksum);

      // Deployment 2: rollback unstable-45.20261021.3
      final d2 = status.deployments[2];
      expect(d2.index, 2);
      expect(d2.version, 'unstable-45.20261021.3');
      expect(d2.booted, isFalse);
      expect(d2.staged, isFalse);
      expect(d2.pinned, isFalse);

      // Deployment 3: rollback stable 44.20261012.1
      final d3 = status.deployments[3];
      expect(d3.index, 3);
      expect(d3.version, '44.20261012.1');
      expect(d3.tag, 'stable');
      expect(status.rollbackDeployments.length, 2);
    });

    test('parses real kargs.txt cleanly', () {
      final raw = File('$fixtureDir/kargs.txt').readAsStringSync();
      final args = OstreeCommands.parseKargs(raw);
      expect(args, contains('rhgb'));
      expect(args, contains('quiet'));
      expect(args, contains('nvidia-drm.modeset=1'));
      expect(args, contains('kvm.ignore_msrs=1'));
      expect(args, contains('modprobe.blacklist=nouveau'));
      expect(args.length, greaterThanOrEqualTo(12));
    });

    test('parses package diff entries from status-verbose.txt', () {
      final raw = File('$fixtureDir/status-verbose.txt').readAsStringSync();
      final entries = OstreeCommands.parseDbDiff(raw);
      expect(entries, isNotEmpty);
      final sevenZip = entries.firstWhere((e) => e.name == '7zip');
      expect(sevenZip.changeType, PackageChangeType.upgraded);
      expect(sevenZip.oldVersion, '26.04-1.fc45');
      expect(sevenZip.newVersion, '26.06-1.fc45');
    });

    test('parses deployment with layered, removed, and local packages', () {
      final dep = OstreeDeployment.fromJson(
        {
          'id': 'default-abc.0',
          'osname': 'default',
          'checksum': 'abcdef1234567890',
          'version': '44.20261012.1',
          'timestamp': 1791850080,
          'booted': true,
          'staged': false,
          'pinned': false,
          'container-image-reference':
              'ostree-image-signed:docker://ghcr.io/ublue-os/bazzite-nvidia:stable',
          'requested-packages': ['tailscale', 'tmux'],
          'requested-local-packages': ['custom-app-1.0'],
          'requested-base-removals': ['firefox'],
        },
        index: 0,
      );
      expect(dep.layeredPackages, ['tailscale', 'tmux']);
      expect(dep.requestedLocalPackages, ['custom-app-1.0']);
      expect(dep.removedPackages, ['firefox']);
      expect(dep.hasModifications, isTrue);
    });
  });

  group('Command construction', () {
    test('pin and unpin use pkexec with exact deployment index', () {
      final pin = OstreeCommands.pin(1);
      expect(pin.effectiveExecutable, '/usr/bin/pkexec');
      expect(pin.effectiveArgs, ['/usr/bin/ostree', 'admin', 'pin', '1']);

      final unpin = OstreeCommands.unpin(2);
      expect(unpin.effectiveExecutable, '/usr/bin/pkexec');
      expect(unpin.effectiveArgs, ['/usr/bin/ostree', 'admin', 'pin', '--unpin', '2']);
    });

    test('check updates is unprivileged, upgrade/rollback/cleanup use pkexec',
        () {
      expect(OstreeCommands.checkUpdates(preview: true).effectiveExecutable,
          '/usr/bin/rpm-ostree');
      expect(OstreeCommands.checkUpdates(preview: true).effectiveArgs,
          ['upgrade', '--preview']);
      expect(OstreeCommands.checkUpdates(preview: false).effectiveArgs,
          ['upgrade', '--check']);

      expect(OstreeCommands.upgrade.effectiveExecutable, '/usr/bin/pkexec');
      expect(OstreeCommands.upgrade.effectiveArgs, ['/usr/bin/rpm-ostree', 'upgrade']);
      expect(OstreeCommands.upgrade.stagesDeployment, isTrue);

      expect(OstreeCommands.rollback.effectiveArgs, ['/usr/bin/rpm-ostree', 'rollback']);
      expect(OstreeCommands.rollback.stagesDeployment, isTrue);

      expect(OstreeCommands.cleanupPending.effectiveArgs,
          ['/usr/bin/rpm-ostree', 'cleanup', '-p']);
      expect(OstreeCommands.cleanupRollback.effectiveArgs,
          ['/usr/bin/rpm-ostree', 'cleanup', '-r']);
      expect(OstreeCommands.cleanupMetadata.effectiveArgs,
          ['/usr/bin/rpm-ostree', 'cleanup', '-m']);
      expect(OstreeCommands.cleanupBase.effectiveArgs,
          ['/usr/bin/rpm-ostree', 'cleanup', '-b']);
    });

    test('rebase preserves signed transport and image repository', () {
      final ref = OstreeCommands.buildImageRef(
        transport: 'ostree-image-signed:docker://',
        registry: 'ghcr.io',
        repository: 'ublue-os/bazzite-nvidia',
        tag: 'stable-44.20261012.1',
      );
      expect(
        ref,
        'ostree-image-signed:docker://ghcr.io/ublue-os/bazzite-nvidia:stable-44.20261012.1',
      );
      final cmd = OstreeCommands.rebase(ref);
      expect(cmd.effectiveExecutable, '/usr/bin/pkexec');
      expect(cmd.effectiveArgs, ['/usr/bin/rpm-ostree', 'rebase', '--', ref]);
      expect(cmd.stagesDeployment, isTrue);
    });

    test('db diff, packages, kargs, timers, and reboot commands', () {
      expect(OstreeCommands.dbDiff().effectiveExecutable, '/usr/bin/rpm-ostree');
      expect(OstreeCommands.dbDiff().effectiveArgs, ['db', 'diff']);
      expect(
        OstreeCommands.dbDiff(fromCommit: 'aaaa1111', toCommit: 'bbbb2222').effectiveArgs,
        ['db', 'diff', '--', 'aaaa1111', 'bbbb2222'],
      );

      expect(
        OstreeCommands.installPackages(['htop', 'tmux']).effectiveArgs,
        ['/usr/bin/rpm-ostree', 'install', '--', 'htop', 'tmux'],
      );
      expect(
        OstreeCommands.uninstallPackages(['htop']).effectiveArgs,
        ['/usr/bin/rpm-ostree', 'uninstall', '--', 'htop'],
      );
      expect(
        OstreeCommands.resetOverrides.effectiveArgs,
        ['/usr/bin/rpm-ostree', 'override', 'reset', '--all'],
      );

      expect(
        OstreeCommands.appendKarg('amd_pstate=active').effectiveArgs,
        ['/usr/bin/rpm-ostree', 'kargs', '--append=amd_pstate=active'],
      );
      expect(
        OstreeCommands.deleteKarg('quiet').effectiveArgs,
        ['/usr/bin/rpm-ostree', 'kargs', '--delete=quiet'],
      );
      expect(
        OstreeCommands.replaceKarg('kvm.ignore_msrs=1', 'kvm.ignore_msrs=0')
            .effectiveArgs,
        ['/usr/bin/rpm-ostree', 'kargs', '--replace=kvm.ignore_msrs=1=0'],
      );
      expect(
        OstreeCommands.replaceKarg('quiet', 'loglevel=3').effectiveArgs,
        ['/usr/bin/rpm-ostree', 'kargs', '--delete=quiet', '--append=loglevel=3'],
      );

      expect(
        OstreeCommands.setTimerEnabled('uupd.timer', true).effectiveArgs,
        ['/usr/bin/systemctl', 'enable', '--now', '--', 'uupd.timer'],
      );
      expect(
        OstreeCommands.setTimerEnabled('rpm-ostreed-automatic.timer', false)
            .effectiveArgs,
        ['/usr/bin/systemctl', 'disable', '--now', '--', 'rpm-ostreed-automatic.timer'],
      );
      expect(OstreeCommands.reboot.effectiveExecutable, '/usr/bin/systemctl');
      expect(OstreeCommands.reboot.effectiveArgs, ['reboot']);
    });

    test('GHCR tag parsing and newest-first sorting', () {
      final tags = [
        'stable-44.20261012.1',
        'unstable-45.20261221',
        'stable',
        'unstable-45.20261118',
        'testing',
        'unstable',
      ].map(GhcrTag.parse).toList()
        ..sort(GhcrTag.compareNewestFirst);

      expect(tags[0].tag, 'stable');
      expect(tags[1].tag, 'testing');
      expect(tags[2].tag, 'unstable');
      expect(tags[3].tag, 'unstable-45.20261221');
      expect(tags[4].tag, 'unstable-45.20261118');
      expect(tags[5].tag, 'stable-44.20261012.1');
    });
  });
}
