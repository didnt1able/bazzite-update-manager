import 'dart:async';

import 'package:flutter/foundation.dart';

import '../backend/commands.dart';
import '../backend/system_backend.dart';
import '../models/ostree_models.dart';

class AppController extends ChangeNotifier {
  AppController({required this.backend});

  final SystemBackend backend;

  OstreeStatus? status;
  bool loadingStatus = false;
  String? statusError;

  List<String> kargs = const [];
  bool loadingKargs = false;
  String? kargsError;

  List<PackageDiffEntry> diffEntries = const [];
  bool loadingDiff = false;
  String? diffError;
  String? diffFromCommit;
  String? diffToCommit;

  List<AutoUpdateTimer> timers = const [];
  bool loadingTimers = false;
  String? timersError;

  List<GhcrTag> ghcrTags = const [];
  bool loadingTags = false;
  String? tagsError;
  String? loadedTagsRepo;

  final List<LogEntry> logs = [];
  bool isRunningOperation = false;
  String? activeOperationLabel;
  String? lastOperationError;
  bool pendingRebootPrompt = false;

  String? checkUpdateOutput;
  DateTime? lastCheckedAt;

  Timer? _autoRefreshTimer;

  bool get isDemoMode => backend.isDemoMode;

  Future<void> initialize() async {
    await refreshStatus();
    await Future.wait([
      refreshKargs(),
      refreshTimers(),
      refreshDiff(),
      refreshRegistryTags(),
    ]);
  }

  Future<void> refreshStatus({bool silent = false}) async {
    if (!silent) {
      loadingStatus = true;
      statusError = null;
      notifyListeners();
    }
    try {
      status = await backend.fetchStatus();
      statusError = null;
    } catch (e) {
      statusError = e.toString();
      if (!silent) {
        _appendLog(LogStream.error, 'Status refresh failed: $e');
      }
    } finally {
      if (!silent) {
        loadingStatus = false;
      }
      notifyListeners();
    }
  }

  Future<void> refreshKargs() async {
    loadingKargs = true;
    kargsError = null;
    notifyListeners();
    try {
      kargs = await backend.fetchKargs();
    } catch (e) {
      kargsError = e.toString();
    } finally {
      loadingKargs = false;
      notifyListeners();
    }
  }

  Future<void> refreshTimers() async {
    loadingTimers = true;
    timersError = null;
    notifyListeners();
    try {
      timers = await backend.fetchAutoUpdateTimers();
    } catch (e) {
      timersError = e.toString();
    } finally {
      loadingTimers = false;
      notifyListeners();
    }
  }

  Future<void> refreshDiff({String? fromCommit, String? toCommit}) async {
    diffFromCommit = fromCommit;
    diffToCommit = toCommit;
    loadingDiff = true;
    diffError = null;
    notifyListeners();
    try {
      diffEntries = await backend.fetchDiff(
        fromCommit: fromCommit,
        toCommit: toCommit,
      );
    } catch (e) {
      diffError = e.toString();
      diffEntries = const [];
    } finally {
      loadingDiff = false;
      notifyListeners();
    }
  }

  Future<void> refreshRegistryTags({bool force = false}) async {
    final dep = status?.bootedDeployment ??
        (status?.deployments.isNotEmpty == true
            ? status!.deployments.first
            : null);
    final repo = dep?.repository ?? 'ublue-os/bazzite-nvidia';
    final registry = dep?.registry ?? 'ghcr.io';
    if (!force && loadedTagsRepo == repo && ghcrTags.isNotEmpty) return;

    loadingTags = true;
    tagsError = null;
    notifyListeners();
    try {
      ghcrTags = await backend.fetchRegistryTags(repo, registry: registry);
      loadedTagsRepo = repo;
    } catch (e) {
      tagsError = e.toString();
    } finally {
      loadingTags = false;
      notifyListeners();
    }
  }

  Future<bool> checkForUpdates({bool preview = true}) async {
    final spec = OstreeCommands.checkUpdates(preview: preview);
    final outputLines = <String>[];
    final ok = await executeOperation(
      spec,
      onLine: (line) => outputLines.add(line),
    );
    checkUpdateOutput = outputLines.isEmpty
        ? (ok ? 'No updates available (system is up to date).' : lastOperationError)
        : outputLines.join('\n');
    lastCheckedAt = DateTime.now();
    notifyListeners();
    return ok;
  }

  Future<bool> executeOperation(
    CommandSpec spec, {
    void Function(String line)? onLine,
    bool refreshAfter = true,
  }) async {
    if (isRunningOperation) return false;

    isRunningOperation = true;
    activeOperationLabel = spec.description;
    lastOperationError = null;
    _appendLog(LogStream.command, '\$ ${spec.displayCommand}');
    notifyListeners();

    _autoRefreshTimer?.cancel();
    _autoRefreshTimer = Timer.periodic(
      const Duration(seconds: 3),
      (_) => refreshStatus(silent: true),
    );

    var exitCode = -1;
    final stderrLines = <String>[];

    try {
      await for (final chunk in backend.runCommand(spec)) {
        if (chunk.line != null) {
          _appendLog(
            chunk.isError ? LogStream.stderr : LogStream.stdout,
            chunk.line!,
          );
          if (chunk.isError) stderrLines.add(chunk.line!);
          onLine?.call(chunk.line!);
          notifyListeners();
        }
        if (chunk.isExit) {
          exitCode = chunk.exitCode!;
        }
      }
    } catch (e) {
      exitCode = 1;
      stderrLines.add(e.toString());
      _appendLog(LogStream.error, 'Operation error: $e');
    } finally {
      _autoRefreshTimer?.cancel();
      _autoRefreshTimer = null;
      isRunningOperation = false;
      activeOperationLabel = null;
    }

    final succeeded = exitCode == 0;
    if (succeeded) {
      _appendLog(LogStream.success, 'Completed: ${spec.description} (exit 0)');
      if (spec.stagesDeployment) {
        pendingRebootPrompt = true;
      }
    } else {
      final errSummary = stderrLines.isNotEmpty
          ? stderrLines.last
          : 'Command exited with code $exitCode';
      lastOperationError = errSummary;
      _appendLog(
        LogStream.error,
        'Failed (${spec.description}): exit code $exitCode',
      );
    }

    notifyListeners();

    if (refreshAfter) {
      await refreshStatus(silent: true);
      if (spec.executable == 'rpm-ostree' &&
          spec.args.isNotEmpty &&
          spec.args.first == 'kargs') {
        await refreshKargs();
      } else if (spec.executable == 'systemctl') {
        await refreshTimers();
      } else if (succeeded && spec.stagesDeployment) {
        await refreshDiff(fromCommit: diffFromCommit, toCommit: diffToCommit);
      }
    }

    return succeeded;
  }

  void dismissRebootPrompt() {
    pendingRebootPrompt = false;
    notifyListeners();
  }

  void clearLogs() {
    logs.clear();
    notifyListeners();
  }

  void _appendLog(LogStream stream, String text) {
    logs.add(LogEntry(timestamp: DateTime.now(), stream: stream, text: text));
    if (logs.length > 2000) {
      logs.removeRange(0, logs.length - 2000);
    }
  }

  @override
  void dispose() {
    _autoRefreshTimer?.cancel();
    super.dispose();
  }
}
