import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../models/ostree_models.dart';
import 'commands.dart';
import 'host_command.dart';
import 'ghcr_service.dart';

class CommandOutputChunk {
  const CommandOutputChunk({
    this.line,
    this.isError = false,
    this.exitCode,
  });

  final String? line;
  final bool isError;
  final int? exitCode;

  bool get isExit => exitCode != null;
}

abstract class SystemBackend {
  bool get isDemoMode;

  Future<OstreeStatus> fetchStatus();
  Future<List<String>> fetchKargs();
  Future<List<PackageDiffEntry>> fetchDiff({
    String? fromCommit,
    String? toCommit,
  });
  Future<List<AutoUpdateTimer>> fetchAutoUpdateTimers();
  Future<List<GhcrTag>> fetchRegistryTags(
    String repository, {
    String registry = 'ghcr.io',
  });
  Stream<CommandOutputChunk> runCommand(CommandSpec spec);
}

class RealSystemBackend implements SystemBackend {
  RealSystemBackend({GhcrService? ghcrService, bool? isFlatpak})
      : _ghcr = ghcrService ?? GhcrService(),
        _isFlatpak = isFlatpak ?? detectFlatpak();

  final GhcrService _ghcr;
  final bool _isFlatpak;

  Future<ProcessResult> _runHost(
    String executable,
    List<String> args,
  ) {
    final command = wrapHostCommand(executable, args, isFlatpak: _isFlatpak);
    return Process.run(command.executable, command.args);
  }

  Future<Process> _startHost(String executable, List<String> args) {
    final command = wrapHostCommand(executable, args, isFlatpak: _isFlatpak);
    return Process.start(command.executable, command.args);
  }

  @override
  bool get isDemoMode => false;

  @override
  Future<OstreeStatus> fetchStatus() async {
    final res = await _runHost(
      OstreeCommands.statusJson.effectiveExecutable,
      OstreeCommands.statusJson.effectiveArgs,
    );
    if (res.exitCode != 0) {
      throw ProcessException(
        'rpm-ostree',
        const ['status', '--json'],
        res.stderr.toString().trim(),
        res.exitCode,
      );
    }
    return OstreeStatus.fromJsonString(res.stdout.toString());
  }

  @override
  Future<List<String>> fetchKargs() async {
    final res = await _runHost(
      OstreeCommands.getKargs.effectiveExecutable,
      OstreeCommands.getKargs.effectiveArgs,
    );
    if (res.exitCode != 0) {
      throw ProcessException(
        'rpm-ostree',
        const ['kargs'],
        res.stderr.toString().trim(),
        res.exitCode,
      );
    }
    return OstreeCommands.parseKargs(res.stdout.toString());
  }

  @override
  Future<List<PackageDiffEntry>> fetchDiff({
    String? fromCommit,
    String? toCommit,
  }) async {
    final spec = OstreeCommands.dbDiff(
      fromCommit: fromCommit,
      toCommit: toCommit,
    );
    final res = await _runHost(spec.effectiveExecutable, spec.effectiveArgs);
    if (res.exitCode != 0) {
      throw ProcessException(
        spec.effectiveExecutable,
        spec.effectiveArgs,
        res.stderr.toString().trim(),
        res.exitCode,
      );
    }
    return OstreeCommands.parseDbDiff(res.stdout.toString());
  }

  @override
  Future<List<AutoUpdateTimer>> fetchAutoUpdateTimers() async {
    const candidates = [
      (
        unit: 'uupd.timer',
        name: 'Universal Blue Auto-Updater (uupd)',
        desc: 'Bazzite automatic OS, Flatpak, and container update timer',
      ),
      (
        unit: 'rpm-ostreed-automatic.timer',
        name: 'rpm-ostree Automatic Updates',
        desc: 'Systemd timer that stages rpm-ostree upgrades in the background',
      ),
    ];

    final results = <AutoUpdateTimer>[];
    for (final c in candidates) {
      final listRes = await _runHost(
        'systemctl',
        ['list-unit-files', c.unit, '--no-legend'],
      );
      final exists = listRes.exitCode == 0 &&
          listRes.stdout.toString().trim().contains(c.unit);
      if (!exists) {
        results.add(
          AutoUpdateTimer(
            unitName: c.unit,
            displayName: c.name,
            description: c.desc,
            exists: false,
            enabled: false,
            active: false,
          ),
        );
        continue;
      }

      final enabledRes = await _runHost('systemctl', ['is-enabled', c.unit]);
      final activeRes = await _runHost('systemctl', ['is-active', c.unit]);
      final enabled = enabledRes.stdout.toString().trim() == 'enabled';
      final active = activeRes.stdout.toString().trim() == 'active';

      String? nextRun;
      final timerRes = await _runHost(
        'systemctl',
        ['show', c.unit, '-p', 'NextElapseUSecRealtime', '--value'],
      );
      final rawNext = timerRes.stdout.toString().trim();
      if (timerRes.exitCode == 0 && rawNext.isNotEmpty && rawNext != 'n/a') {
        nextRun = rawNext;
      }

      results.add(
        AutoUpdateTimer(
          unitName: c.unit,
          displayName: c.name,
          description: c.desc,
          exists: true,
          enabled: enabled,
          active: active,
          nextRun: nextRun,
        ),
      );
    }
    return results;
  }

  @override
  Future<List<GhcrTag>> fetchRegistryTags(
    String repository, {
    String registry = 'ghcr.io',
  }) {
    return _ghcr.fetchTags(repository, registry: registry);
  }

  @override
  Stream<CommandOutputChunk> runCommand(CommandSpec spec) {
    final controller = StreamController<CommandOutputChunk>();

    Future<void>(() async {
      try {
        final proc = await _startHost(
          spec.effectiveExecutable,
          spec.effectiveArgs,
        );

        final stdoutDone = proc.stdout
            .transform(utf8.decoder)
            .transform(const LineSplitter())
            .listen(
              (line) => controller.add(CommandOutputChunk(line: line)),
              onError: (Object e) => controller.add(
                CommandOutputChunk(line: e.toString(), isError: true),
              ),
            )
            .asFuture<void>();

        final stderrDone = proc.stderr
            .transform(utf8.decoder)
            .transform(const LineSplitter())
            .listen(
              (line) =>
                  controller.add(CommandOutputChunk(line: line, isError: true)),
              onError: (Object e) => controller.add(
                CommandOutputChunk(line: e.toString(), isError: true),
              ),
            )
            .asFuture<void>();

        await Future.wait([stdoutDone, stderrDone]);
        final code = await proc.exitCode;
        controller.add(CommandOutputChunk(exitCode: code));
      } catch (e) {
        controller.add(
          CommandOutputChunk(line: 'Failed to start process: $e', isError: true),
        );
        controller.add(const CommandOutputChunk(exitCode: 127));
      } finally {
        await controller.close();
      }
    });

    return controller.stream;
  }
}

class DemoSystemBackend implements SystemBackend {
  DemoSystemBackend({
    this.fixtureDir = 'test/fixtures',
  });

  /// Finds the fixtures in the current project or above a built executable.
  static String defaultFixtureDir() {
    const relative = 'test/fixtures';
    bool exists(String dir) =>
        File('$dir/rpmostree-status.json').existsSync() &&
        File('$dir/kargs.txt').existsSync();

    if (exists(relative)) return relative;
    var dir = File(Platform.resolvedExecutable).parent;
    while (true) {
      final bundled = '${dir.path}/data/flutter_assets/test/fixtures';
      if (exists(bundled)) return bundled;
      final candidate = '${dir.path}/$relative';
      if (exists(candidate)) return candidate;
      final parent = dir.parent;
      if (parent.path == dir.path) break;
      dir = parent;
    }
    return relative;
  }

  final String fixtureDir;

  OstreeStatus? _status;
  List<String>? _kargs;
  List<PackageDiffEntry>? _diff;
  List<AutoUpdateTimer> _timers = const [
    AutoUpdateTimer(
      unitName: 'uupd.timer',
      displayName: 'Universal Blue Auto-Updater (uupd)',
      description: 'Bazzite automatic OS, Flatpak, and container update timer',
      exists: true,
      enabled: true,
      active: true,
      nextRun: 'Wed 2026-12-30 04:00:00 EST',
    ),
    AutoUpdateTimer(
      unitName: 'rpm-ostreed-automatic.timer',
      displayName: 'rpm-ostree Automatic Updates',
      description:
          'Systemd timer that stages rpm-ostree upgrades in the background',
      exists: true,
      enabled: false,
      active: false,
    ),
  ];

  @override
  bool get isDemoMode => true;

  @override
  Future<OstreeStatus> fetchStatus() async {
    if (_status != null) return _status!;
    final raw = File('$fixtureDir/rpmostree-status.json').readAsStringSync();
    _status = OstreeStatus.fromJsonString(raw);
    return _status!;
  }

  @override
  Future<List<String>> fetchKargs() async {
    if (_kargs != null) return List<String>.from(_kargs!);
    final raw = File('$fixtureDir/kargs.txt').readAsStringSync();
    _kargs = OstreeCommands.parseKargs(raw);
    return List<String>.from(_kargs!);
  }

  @override
  Future<List<PackageDiffEntry>> fetchDiff({
    String? fromCommit,
    String? toCommit,
  }) async {
    if (_diff != null) return _diff!;
    final file = File('$fixtureDir/status-verbose.txt');
    if (file.existsSync()) {
      final raw = file.readAsStringSync();
      _diff = OstreeCommands.parseDbDiff(raw);
    } else {
      _diff = const [];
    }
    return _diff!;
  }

  @override
  Future<List<AutoUpdateTimer>> fetchAutoUpdateTimers() async {
    return List<AutoUpdateTimer>.from(_timers);
  }

  @override
  Future<List<GhcrTag>> fetchRegistryTags(
    String repository, {
    String registry = 'ghcr.io',
  }) async {
    // Demo mode uses fixtures first so UI/tests never hang on network.
    final fixtureFile = File('$fixtureDir/ghcr-tags.json');
    if (fixtureFile.existsSync()) {
      try {
        final raw = fixtureFile.readAsStringSync();
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          return decoded
              .map((e) => GhcrTag.parse(e.toString()))
              .toList()
            ..sort(GhcrTag.compareNewestFirst);
        }
      } catch (_) {}
    }
    return [
      'stable',
      'testing',
      'unstable',
      'unstable-45.20261221',
      'unstable-45.20261118',
      'unstable-45.20261021.3',
      'testing-45.20261229',
      'stable-44.20261012.1',
    ].map(GhcrTag.parse).toList()
      ..sort(GhcrTag.compareNewestFirst);
  }

  @override
  Stream<CommandOutputChunk> runCommand(CommandSpec spec) async* {
    yield CommandOutputChunk(line: '[demo] Executing: ${spec.displayCommand}');
    await Future<void>.delayed(const Duration(milliseconds: 120));

    if (spec.executable == 'ostree' &&
        spec.args.length >= 3 &&
        spec.args[0] == 'admin' &&
        spec.args[1] == 'pin') {
      final unpin = spec.args[2] == '--unpin';
      final idx = int.tryParse(unpin ? spec.args[3] : spec.args[2]) ?? -1;
      final cur = await fetchStatus();
      if (idx >= 0 && idx < cur.deployments.length) {
        final updated = [...cur.deployments];
        updated[idx] = updated[idx].copyWith(pinned: !unpin);
        _status = cur.copyWithDeployments(updated);
        yield CommandOutputChunk(
          line: 'Deployment $idx is now ${unpin ? 'unpinned' : 'pinned'}.',
        );
      }
    } else if (spec.executable == 'rpm-ostree' &&
        spec.args.isNotEmpty &&
        spec.args[0] == 'upgrade' &&
        (spec.args.contains('--preview') || spec.args.contains('--check'))) {
      yield const CommandOutputChunk(
        line: 'AvailableUpdate:',
      );
      yield const CommandOutputChunk(
        line: '        Version: unstable-45.20261221 (2026-12-21T05:14:25Z)',
      );
      yield const CommandOutputChunk(
        line: '         Commit: 30c501b08cbd10d07eeedf4a6b2939a9f0e6331af91a0087cb374b1b97c783e8',
      );
      yield const CommandOutputChunk(
        line: '         Digest: sha256:738c55e76f5d6553fe756df1f228327eb3cc4c07e5e1b79e63e85b3be32c9305',
      );
    } else if (spec.executable == 'rpm-ostree' &&
        spec.args.isNotEmpty &&
        spec.args[0] == 'kargs') {
      final kargs = await fetchKargs();
      for (final a in spec.args.skip(1)) {
        if (a.startsWith('--append=')) {
          kargs.add(a.substring('--append='.length));
        } else if (a.startsWith('--delete=')) {
          kargs.remove(a.substring('--delete='.length));
        } else if (a.startsWith('--replace=')) {
          final body = a.substring('--replace='.length);
          final parts = body.split('=');
          if (parts.length >= 3) {
            final oldFull = '${parts[0]}=${parts[1]}';
            final newFull = '${parts[0]}=${parts.sublist(2).join('=')}';
            final i = kargs.indexOf(oldFull);
            if (i != -1) kargs[i] = newFull;
          }
        }
      }
      _kargs = kargs;
      yield const CommandOutputChunk(line: 'Staging kernel argument changes...');
    } else if (spec.executable == 'systemctl' &&
        spec.args.length >= 3 &&
        (spec.args[0] == 'enable' || spec.args[0] == 'disable')) {
      final enable = spec.args[0] == 'enable';
      final unit = spec.args.last;
      _timers = _timers
          .map((t) => t.unitName == unit
              ? t.copyWith(enabled: enable, active: enable)
              : t)
          .toList();
      yield CommandOutputChunk(
        line: '${enable ? 'Enabled' : 'Disabled'} $unit.',
      );
    } else {
      yield CommandOutputChunk(line: 'Simulated: ${spec.description}');
    }

    yield const CommandOutputChunk(line: 'Done.');
    yield const CommandOutputChunk(exitCode: 0);
  }
}
