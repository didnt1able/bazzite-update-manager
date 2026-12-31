import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter/services.dart' show rootBundle;

import '../models/ostree_models.dart';
import 'commands.dart';
import 'input_validator.dart';
import 'ghcr_service.dart';
import 'rpm_ostree_dbus.dart';

export 'rpm_ostree_dbus.dart' show CommandOutputChunk;

abstract class SystemBackend {
  bool get isDemoMode;
  String get activeBackendLabel;
  Stream<void> get statusChanges;
  bool get hasPushStatusUpdates;

  Future<OstreeStatus> fetchStatus();
  Future<List<String>> fetchKargs();
  Future<List<PackageDiffEntry>> fetchDiff({
    String? fromCommit,
    String? toCommit,
  });
  Future<List<AutoUpdateTimer>> fetchAutoUpdateTimers();
  Future<UupdStatus> fetchUupdStatus();
  Future<List<GhcrTag>> fetchRegistryTags(
    String repository, {
    String registry = 'ghcr.io',
  });
  Stream<CommandOutputChunk> runCommand(CommandSpec spec);
  Future<void> cancelActiveOperation();
  Future<void> dispose();
}

class RealSystemBackend implements SystemBackend {
  RealSystemBackend({
    GhcrService? ghcrService,
    RpmOstreeDbusClient? dbusClient,
    this.enableDbus = true,
  })  : _ghcr = ghcrService ?? GhcrService(),
        _dbus = dbusClient ?? RpmOstreeDbusClient();

  static const Duration readTimeout = Duration(seconds: 15);
  static const Duration diffTimeout = Duration(seconds: 30);

  final GhcrService _ghcr;
  final RpmOstreeDbusClient _dbus;
  final bool enableDbus;

  bool _usingDbus = false;
  String? _dbusFallbackReason;
  Process? _activeProcess;
  Process? _activeJournalProcess;
  bool _activeOpIsDbus = false;
  bool _activeOpCancelRequested = false;
  bool _activeOpIsRpmOstreeCli = false;

  @override
  bool get isDemoMode => false;

  @override
  String get activeBackendLabel {
    if (_usingDbus) return 'D-Bus (org.projectatomic.rpmostree1)';
    if (_dbusFallbackReason != null) {
      return 'CLI fallback (rpm-ostree)';
    }
    return 'CLI (rpm-ostree)';
  }

  String? get dbusFallbackReason => _dbusFallbackReason;

  @override
  Stream<void> get statusChanges => _dbus.onStatusChanged;

  @override
  bool get hasPushStatusUpdates => _usingDbus && _dbus.hasSignalSubscription;

  static const int _maxReadOutputBytes = 8 * 1024 * 1024; // 8 MiB

  /// Builds a minimal, sanitized environment for child system commands,
  /// explicitly excluding AppImage LD_LIBRARY_PATH, LD_PRELOAD, and unrelated
  /// user secrets.
  static Map<String, String> _sanitizedEnvironment() {
    const passthrough = <String>[
      'LANG',
      'LC_ALL',
      'LC_CTYPE',
      'HOME',
      'USER',
      'LOGNAME',
      'XDG_RUNTIME_DIR',
      'DBUS_SESSION_BUS_ADDRESS',
      'DISPLAY',
      'WAYLAND_DISPLAY',
      'XAUTHORITY',
      'TERM',
    ];
    final env = <String, String>{
      'PATH': '/usr/bin:/usr/sbin:/bin:/sbin',
    };
    final parent = Platform.environment;
    for (final key in passthrough) {
      final value = parent[key];
      if (value != null && value.isNotEmpty) {
        env[key] = value;
      }
    }
    return env;
  }

  Future<ProcessResult> _runWithTimeout(
    String executable,
    List<String> args, {
    Duration timeout = readTimeout,
  }) async {
    final resolved = TrustedBinaries.resolve(executable);
    final process = await Process.start(
      resolved,
      args,
      environment: _sanitizedEnvironment(),
      includeParentEnvironment: false,
    );

    final stdoutBytes = <int>[];
    final stderrBytes = <int>[];
    var truncated = false;

    final outSub = process.stdout.listen((chunk) {
      if (stdoutBytes.length + chunk.length <= _maxReadOutputBytes) {
        stdoutBytes.addAll(chunk);
      } else {
        truncated = true;
      }
    });
    final errSub = process.stderr.listen((chunk) {
      if (stderrBytes.length + chunk.length <= 512 * 1024) {
        stderrBytes.addAll(chunk);
      }
    });

    try {
      final exitCode = await process.exitCode.timeout(
        timeout,
        onTimeout: () {
          process.kill(ProcessSignal.sigterm);
          throw TimeoutException(
            '$resolved ${args.join(' ')} timed out after ${timeout.inSeconds}s',
          );
        },
      );
      await Future.wait([outSub.asFuture<void>(), errSub.asFuture<void>()]);
      const decoder = Utf8Decoder(allowMalformed: true);
      final outStr = decoder.convert(stdoutBytes);
      final errStr = decoder.convert(stderrBytes);
      if (truncated) {
        throw StateError('$resolved output exceeded ${_maxReadOutputBytes ~/ (1024 * 1024)} MiB');
      }
      return ProcessResult(process.pid, exitCode, outStr, errStr);
    } catch (_) {
      await outSub.cancel();
      await errSub.cancel();
      process.kill(ProcessSignal.sigkill);
      rethrow;
    }
  }

  @override
  Future<OstreeStatus> fetchStatus() async {
    if (enableDbus) {
      try {
        final status = await _dbus.fetchStatus();
        _usingDbus = true;
        _dbusFallbackReason = null;
        return status;
      } catch (e) {
        _usingDbus = false;
        _dbusFallbackReason = e.toString();
      }
    }

    final res = await _runWithTimeout(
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
    final raw = res.stdout.toString();
    return Isolate.run(() => OstreeStatus.fromJsonString(raw));
  }

  @override
  Future<List<String>> fetchKargs() async {
    final res = await _runWithTimeout(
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
    final res = await _runWithTimeout(
      spec.effectiveExecutable,
      spec.effectiveArgs,
      timeout: diffTimeout,
    );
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
    final res = await _runWithTimeout(
      'systemctl',
      const [
        'show',
        'uupd.timer',
        'rpm-ostreed-automatic.timer',
        '-p',
        'Id,LoadState,UnitFileState,ActiveState,NextElapseUSecRealtime',
      ],
    );
    if (res.exitCode != 0) {
      throw ProcessException(
        'systemctl',
        const ['show'],
        res.stderr.toString().trim(),
        res.exitCode,
      );
    }
    return OstreeCommands.parseSystemctlShowTimers(res.stdout.toString());
  }

  @override
  Future<UupdStatus> fetchUupdStatus() async {
    final available = File(TrustedBinaries.uupd).existsSync();
    if (!available) {
      return const UupdStatus(available: false, canRunPasswordless: false);
    }

    var canRunPasswordless = false;
    try {
      final show = await _runWithTimeout(
        'systemctl',
        const ['show', 'uupd-manual.service', '-p', 'LoadState'],
      );
      if (show.exitCode == 0 &&
          show.stdout.toString().contains('LoadState=loaded')) {
        canRunPasswordless = true;
      }
    } catch (_) {}

    List<String> recentLogs = const [];
    String? summary;
    try {
      final j = await _runWithTimeout(
        'journalctl',
        const [
          '-u',
          'uupd.service',
          '-u',
          'uupd-manual.service',
          '-n',
          '20',
          '--no-pager',
        ],
      );
      if (j.exitCode == 0) {
        final lines = j.stdout
            .toString()
            .split('\n')
            .map((l) => l.trimRight())
            .where((l) => l.isNotEmpty)
            .toList();
        recentLogs = lines;
        if (lines.isNotEmpty) {
          summary = lines.last;
        }
      }
    } catch (_) {}

    return UupdStatus(
      available: true,
      canRunPasswordless: canRunPasswordless,
      lastRunSummary: summary,
      recentLogs: recentLogs,
    );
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

    () async {
      _activeOpCancelRequested = false;
      _activeOpIsRpmOstreeCli =
          TrustedBinaries.basename(spec.executable) == 'rpm-ostree';

      // Try D-Bus first for supported rpm-ostree mutating operations.
      if (enableDbus) {
        final dbusAction = RpmOstreeDbusMapper.resolveAction(spec);
        if (dbusAction != null) {
          try {
            final txAddress = await _dbus.startTransactionAddress(dbusAction);
            _usingDbus = true;
            _dbusFallbackReason = null;
            _activeOpIsDbus = true;
            if (_activeOpCancelRequested) {
              await _dbus.cancelActiveTransaction();
            }
            controller.add(
              CommandOutputChunk(
                line: 'Using rpm-ostree D-Bus (${dbusAction.method.name})',
              ),
            );
            await for (final chunk in _dbus.streamTransaction(txAddress)) {
              controller.add(chunk);
            }
            _activeOpIsDbus = false;
            _activeOpIsRpmOstreeCli = false;
            await controller.close();
            return;
          } catch (e) {
            _activeOpIsDbus = false;
            if (RpmOstreeDbusClient.isNonFallbackError(e)) {
              controller.add(
                CommandOutputChunk(
                  line: e.toString(),
                  isError: true,
                ),
              );
              controller.add(const CommandOutputChunk(exitCode: 126));
              await controller.close();
              return;
            }
            _dbusFallbackReason = e.toString();
            controller.add(
              CommandOutputChunk(
                line: 'D-Bus unavailable ($e); falling back to CLI...',
              ),
            );
          }
        }
      }

      if (_activeOpCancelRequested) {
        controller.add(const CommandOutputChunk(exitCode: 130));
        _activeOpIsRpmOstreeCli = false;
        await controller.close();
        return;
      }

      // CLI path (also used for pin, rebase, kargs, systemctl, uupd, etc.)
      await _runCliCommand(spec, controller);
      _activeOpIsRpmOstreeCli = false;
    }();

    return controller.stream;
  }

  Future<void> _runCliCommand(
    CommandSpec spec,
    StreamController<CommandOutputChunk> controller,
  ) async {
    Process? journalProc;
    try {
      final isUupdUnit = TrustedBinaries.basename(spec.executable) == 'systemctl' &&
          spec.args.length >= 2 &&
          spec.args[0] == 'start' &&
          spec.args[1] == 'uupd-manual.service';

      if (isUupdUnit) {
        try {
          journalProc = await Process.start(
            TrustedBinaries.journalctl,
            const ['-u', 'uupd-manual.service', '-f', '-n', '0', '--no-pager'],
            environment: _sanitizedEnvironment(),
            includeParentEnvironment: false,
          );
          _activeJournalProcess = journalProc;
          journalProc.stdout
              .transform(const Utf8Decoder(allowMalformed: true))
              .transform(const LineSplitter())
              .listen(
                (line) {
                  if (!controller.isClosed) {
                    controller.add(CommandOutputChunk(line: line));
                  }
                },
                onError: (_) {},
              );
        } catch (_) {}
      }

      final process = await Process.start(
        spec.effectiveExecutable,
        spec.effectiveArgs,
        environment: _sanitizedEnvironment(),
        includeParentEnvironment: false,
      );
      _activeProcess = process;

      final stdoutSplitter = LineProgressSplitter();
      final stderrSplitter = LineProgressSplitter();

      final stdoutDone = process.stdout
          .transform(const Utf8Decoder(allowMalformed: true))
          .listen((chunk) {
            for (final item in stdoutSplitter.add(chunk)) {
              if (!controller.isClosed) {
                controller.add(
                  CommandOutputChunk(
                    line: item.line,
                    replaceLastLine: item.replaceLast,
                  ),
                );
              }
            }
          })
          .asFuture<void>();

      final stderrDone = process.stderr
          .transform(const Utf8Decoder(allowMalformed: true))
          .listen((chunk) {
            for (final item in stderrSplitter.add(chunk)) {
              if (!controller.isClosed) {
                controller.add(
                  CommandOutputChunk(
                    line: item.line,
                    isError: true,
                    replaceLastLine: item.replaceLast,
                  ),
                );
              }
            }
          })
          .asFuture<void>();

      final code = await process.exitCode;
      await Future.wait([stdoutDone, stderrDone]);

      for (final item in stdoutSplitter.flush()) {
        if (!controller.isClosed) {
          controller.add(
            CommandOutputChunk(
              line: item.line,
              replaceLastLine: item.replaceLast,
            ),
          );
        }
      }
      for (final item in stderrSplitter.flush()) {
        if (!controller.isClosed) {
          controller.add(
            CommandOutputChunk(
              line: item.line,
              isError: true,
              replaceLastLine: item.replaceLast,
            ),
          );
        }
      }

      if (!controller.isClosed) {
        controller.add(CommandOutputChunk(exitCode: code));
      }
    } catch (e) {
      if (!controller.isClosed) {
        controller.add(CommandOutputChunk(line: e.toString(), isError: true));
        controller.add(const CommandOutputChunk(exitCode: 1));
      }
    } finally {
      _activeProcess = null;
      if (journalProc != null) {
        journalProc.kill(ProcessSignal.sigterm);
        if (_activeJournalProcess == journalProc) {
          _activeJournalProcess = null;
        }
      }
      if (!controller.isClosed) {
        await controller.close();
      }
    }
  }

  @override
  Future<void> cancelActiveOperation() async {
    _activeOpCancelRequested = true;
    if (_activeOpIsDbus) {
      await _dbus.cancelActiveTransaction();
    } else if (_activeOpIsRpmOstreeCli) {
      try {
        await _runWithTimeout(
          TrustedBinaries.rpmOstree,
          const ['cancel'],
          timeout: const Duration(seconds: 5),
        );
      } catch (_) {}
    }
    _activeProcess?.kill(ProcessSignal.sigterm);
    _activeJournalProcess?.kill(ProcessSignal.sigterm);
  }

  @override
  Future<void> dispose() async {
    await cancelActiveOperation();
    await _dbus.dispose();
  }
}

class DemoSystemBackend implements SystemBackend {
  DemoSystemBackend({this.fixtureDir});

  final String? fixtureDir;

  OstreeStatus? _status;
  List<String>? _kargs;
  bool _cancelRequested = false;

  List<AutoUpdateTimer> _timers = const [
    AutoUpdateTimer(
      unitName: 'uupd.timer',
      displayName: 'Universal Update (uupd)',
      description:
          'Bazzite automatic update timer (system, Flatpaks, Distrobox, Brew)',
      exists: true,
      enabled: true,
      active: true,
      nextRun: 'Wed 2026-12-30 23:00:00 EST',
    ),
    AutoUpdateTimer(
      unitName: 'rpm-ostreed-automatic.timer',
      displayName: 'rpm-ostreed Automatic Updates',
      description: 'Built-in rpm-ostree automatic staging timer',
      exists: true,
      enabled: false,
      active: false,
    ),
  ];

  @override
  bool get isDemoMode => true;

  @override
  String get activeBackendLabel => 'Demo (fixture data)';

  @override
  Stream<void> get statusChanges => const Stream<void>.empty();

  @override
  bool get hasPushStatusUpdates => false;

  Future<String> _readFixture(String diskName, String assetPath) async {
    if (fixtureDir != null) {
      final f = File('$fixtureDir/$diskName');
      if (f.existsSync()) {
        return f.readAsStringSync();
      }
    }
    return rootBundle.loadString(assetPath);
  }

  @override
  Future<OstreeStatus> fetchStatus() async {
    if (_status != null) return _status!;
    final raw = await _readFixture(
      'rpmostree-status.json',
      'assets/demo/status.json',
    );
    _status = OstreeStatus.fromJsonString(raw);
    return _status!;
  }

  @override
  Future<List<String>> fetchKargs() async {
    if (_kargs != null) return List<String>.from(_kargs!);
    final raw = await _readFixture('kargs.txt', 'assets/demo/kargs.txt');
    _kargs = OstreeCommands.parseKargs(raw);
    return List<String>.from(_kargs!);
  }

  @override
  Future<List<PackageDiffEntry>> fetchDiff({
    String? fromCommit,
    String? toCommit,
  }) async {
    if (fixtureDir != null) {
      final f = File('$fixtureDir/status-verbose.txt');
      if (f.existsSync()) {
        return OstreeCommands.parseDbDiff(f.readAsStringSync());
      }
    }
    return const [
      PackageDiffEntry(
        name: 'kernel',
        changeType: PackageChangeType.upgraded,
        oldVersion: '6.17.7-ba20.fc43',
        newVersion: '6.17.7-ba22.fc43',
      ),
      PackageDiffEntry(
        name: 'mesa-dri-drivers',
        changeType: PackageChangeType.upgraded,
        oldVersion: '25.2.7-2.fc43',
        newVersion: '25.2.7-3.fc43',
      ),
      PackageDiffEntry(
        name: 'steam',
        changeType: PackageChangeType.upgraded,
        oldVersion: '1.0.0.84-1.fc43',
        newVersion: '1.0.0.85-1.fc43',
      ),
    ];
  }

  @override
  Future<List<AutoUpdateTimer>> fetchAutoUpdateTimers() async =>
      List<AutoUpdateTimer>.from(_timers);

  @override
  Future<UupdStatus> fetchUupdStatus() async => const UupdStatus(
        available: true,
        canRunPasswordless: true,
        lastRunSummary: 'Dec 30 06:00:14 bazzite uupd[4102]: All updates completed successfully',
        recentLogs: [
          'Dec 30 05:59:10 bazzite uupd[4102]: Starting universal update...',
          'Dec 30 05:59:24 bazzite uupd[4102]: System image up to date',
          'Dec 30 05:59:48 bazzite uupd[4102]: Updated 2 Flatpak runtimes',
          'Dec 30 06:00:14 bazzite uupd[4102]: All updates completed successfully',
        ],
      );

  @override
  Future<List<GhcrTag>> fetchRegistryTags(
    String repository, {
    String registry = 'ghcr.io',
  }) async {
    const sampleTags = [
      'stable',
      'testing',
      'unstable',
      'stable-43',
      'testing-43',
      'unstable-43',
      '43.20261229.1',
      '43.20261228.0',
      '43.20261227.0',
      'testing-43.20261229.1',
      'testing-43.20261228.0',
      'unstable-43.20261229.1',
      'unstable-43.20261228.0',
      'unstable-43.20261227.0',
    ];
    final parsed = sampleTags.map(GhcrTag.parse).toList()
      ..sort(GhcrTag.compareNewestFirst);
    return parsed;
  }

  @override
  Stream<CommandOutputChunk> runCommand(CommandSpec spec) async* {
    _cancelRequested = false;
    yield CommandOutputChunk(
      line: '[DEMO] Starting: ${spec.description}',
      progressPercent: 5,
      progressLabel: spec.description,
    );

    const steps = <(double, String)>[
      (25, 'Pulling image manifest...'),
      (55, 'Receiving objects: 142/256 (55%)'),
      (85, 'Checking out tree and staging deployment...'),
    ];
    for (final (pct, label) in steps) {
      await Future<void>.delayed(const Duration(milliseconds: 180));
      if (_cancelRequested) {
        yield const CommandOutputChunk(
          line: '[DEMO] Operation cancelled by user.',
          isError: true,
        );
        yield const CommandOutputChunk(exitCode: 130);
        return;
      }
      yield CommandOutputChunk(
        line: label,
        replaceLastLine: pct == 55,
        progressPercent: pct,
        progressLabel: label,
      );
    }

    if (spec.executable == 'ostree' &&
        spec.args.length >= 3 &&
        spec.args[0] == 'admin' &&
        spec.args[1] == 'pin') {
      final unpin = spec.args[2] == '--unpin';
      final idx = int.tryParse(spec.args.last) ?? 0;
      final s = await fetchStatus();
      final updated = s.deployments
          .map((d) => d.index == idx ? d.copyWith(pinned: !unpin) : d)
          .toList();
      _status = s.copyWithDeployments(updated);
      yield CommandOutputChunk(
        line: unpin
            ? 'Deployment $idx is now unpinned.'
            : 'Deployment $idx is now pinned.',
      );
    } else if (spec.executable == 'rpm-ostree' &&
        spec.args.length >= 2 &&
        spec.args[0] == 'upgrade' &&
        (spec.args[1] == '--preview' || spec.args[1] == '--check')) {
      yield const CommandOutputChunk(
        line: 'AvailableUpdate:',
      );
      yield const CommandOutputChunk(
        line: '        Version: 43.20261230.1 (2026-12-30T08:15:00Z)',
      );
      yield const CommandOutputChunk(
        line:
            '         Commit: 30c501b08cbd10d07eeedf4a6b2939a9f0e6331af91a0087cb374b1b97c783e8',
      );
      yield const CommandOutputChunk(
        line:
            '         Digest: sha256:738c55e76f5d6553fe756df1f228327eb3cc4c07e5e1b79e63e85b3be32c9305',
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

    yield const CommandOutputChunk(
      line: 'Done.',
      progressPercent: 100,
      progressLabel: 'Done',
    );
    yield const CommandOutputChunk(exitCode: 0);
  }

  @override
  Future<void> cancelActiveOperation() async {
    _cancelRequested = true;
  }

  @override
  Future<void> dispose() async {}
}
