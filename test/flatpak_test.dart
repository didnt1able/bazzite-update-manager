import 'dart:io';

import 'package:bazzite_ostree_manager/backend/commands.dart';
import 'package:bazzite_ostree_manager/backend/host_command.dart';
import 'package:bazzite_ostree_manager/models/ostree_models.dart';
import 'package:flutter_test/flutter_test.dart';

List<String> wrapped(CommandSpec spec, {bool flatpak = true}) => wrapHostCommand(
      spec.effectiveExecutable,
      spec.effectiveArgs,
      isFlatpak: flatpak,
    ).argv;

void main() {
  integrationTests();
  test('detects Flatpak from the environment or /.flatpak-info', () {
    expect(
      detectFlatpakFrom(
        environment: {'FLATPAK_ID': 'io.github.didnt1able.BazziteUpdateManager'},
        flatpakInfoExists: () => false,
      ),
      isTrue,
    );
    expect(
      detectFlatpakFrom(environment: {}, flatpakInfoExists: () => true),
      isTrue,
    );
    expect(
      detectFlatpakFrom(environment: {}, flatpakInfoExists: () => false),
      isFalse,
    );
    expect(
      detectFlatpakFrom(
        environment: {'FLATPAK_ID': ''},
        flatpakInfoExists: () => false,
      ),
      isFalse,
    );
  });

  test('Flatpak routes host commands through flatpak-spawn --host', () {
    expect(wrapped(OstreeCommands.statusJson),
        ['flatpak-spawn', '--host', 'rpm-ostree', 'status', '--json']);
    expect(wrapped(OstreeCommands.pin(1)),
        ['flatpak-spawn', '--host', 'pkexec', 'ostree', 'admin', 'pin', '1']);
    expect(wrapped(OstreeCommands.upgrade),
        ['flatpak-spawn', '--host', 'pkexec', 'rpm-ostree', 'upgrade']);
    expect(wrapped(OstreeCommands.reboot),
        ['flatpak-spawn', '--host', 'systemctl', 'reboot']);
    expect(
      wrapHostCommand(
        'journalctl',
        ['-u', 'uupd.service', '--grep=two words'],
        isFlatpak: true,
      ).argv,
      [
        'flatpak-spawn',
        '--host',
        'journalctl',
        '-u',
        'uupd.service',
        '--grep=two words',
      ],
    );
  });

  test('native commands keep their original executable and arguments', () {
    expect(wrapped(OstreeCommands.statusJson, flatpak: false),
        ['rpm-ostree', 'status', '--json']);
    expect(wrapped(OstreeCommands.pin(0), flatpak: false),
        ['pkexec', 'ostree', 'admin', 'pin', '0']);
  });
}

void integrationTests() {
  test('real backend routes every host operation in Flatpak mode', () async {
    final dir = await Directory.systemTemp.createTemp('bazzite-flatpak-test-');
    try {
      final root = Directory.current.path;
      final log = File(joinPath(dir.path, 'calls'));
      final fake = File(joinPath(dir.path, 'flatpak-spawn'));
      await fake.writeAsString(r'''#!/bin/sh
for arg in "$@"; do printf '<%s>' "$arg" >> "$BUM_CALL_LOG"; done
printf '\n' >> "$BUM_CALL_LOG"
echo 'fake host output'
exit 3
''');
      expect((await Process.run('chmod', ['+x', fake.path])).exitCode, 0);

      final probe = File(joinPath(dir.path, 'probe.dart'));
      final backendUri = Uri.file(joinPath(root, 'lib/backend/system_backend.dart'));
      final commandsUri = Uri.file(joinPath(root, 'lib/backend/commands.dart'));
      await probe.writeAsString([
        "import '$backendUri';",
        "import '$commandsUri';",
        r'''
Future<void> main() async {
  final backend = RealSystemBackend(isFlatpak: true);
  try { await backend.fetchStatus(); } catch (_) {}
  try { await backend.fetchKargs(); } catch (_) {}
  try { await backend.fetchDiff(fromCommit: 'a', toCommit: 'b'); } catch (_) {}
  await backend.fetchAutoUpdateTimers();
  await backend.runCommand(OstreeCommands.upgrade).drain<void>();
}
''',
      ].join('\n'));

      final executable = File(Platform.resolvedExecutable);
      final candidates = [
        joinPath(executable.parent.path, 'dart'),
        '/opt/flutter/bin/dart',
      ];
      var dart = 'dart';
      for (final candidate in candidates) {
        if (File(candidate).existsSync()) {
          dart = candidate;
          break;
        }
      }
      final flutterRoot = Platform.environment['FLUTTER_ROOT'];
      if (flutterRoot != null) dart = joinPath(flutterRoot, 'bin/dart');

      final result = await Process.run(
        dart,
        [
          joinPath('--packages=$root', '.dart_tool/package_config.json'),
          probe.path,
        ],
        environment: {
          'PATH': [dir.path, '/usr/bin', '/bin'].join(':'),
          'BUM_CALL_LOG': log.path,
        },
      );
      expect(result.exitCode, 0, reason: result.stderr.toString());
      expect(await log.readAsLines(), [
        '<--host><rpm-ostree><status><--json>',
        '<--host><rpm-ostree><kargs>',
        '<--host><rpm-ostree><db><diff><a><b>',
        '<--host><systemctl><list-unit-files><uupd.timer><--no-legend>',
        '<--host><systemctl><list-unit-files><rpm-ostreed-automatic.timer><--no-legend>',
        '<--host><pkexec><rpm-ostree><upgrade>',
      ]);
    } finally {
      await dir.delete(recursive: true);
    }
  });
}

String joinPath(String a, String b) => '$a/$b';
