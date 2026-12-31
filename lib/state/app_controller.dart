import 'dart:async';

import 'package:flutter/foundation.dart';

import '../backend/commands.dart';
import '../backend/input_validator.dart';
import '../backend/system_backend.dart';
import '../models/ostree_models.dart';

/// Immutable snapshot of the currently running operation.
class OperationState {
  const OperationState({
    this.isRunning = false,
    this.label,
    this.cancelling = false,
    this.lastError,
  });

  final bool isRunning;
  final String? label;
  final bool cancelling;
  final String? lastError;

  OperationState copyWith({
    bool? isRunning,
    String? label,
    bool clearLabel = false,
    bool? cancelling,
    String? lastError,
    bool clearError = false,
  }) {
    return OperationState(
      isRunning: isRunning ?? this.isRunning,
      label: clearLabel ? null : (label ?? this.label),
      cancelling: cancelling ?? this.cancelling,
      lastError: clearError ? null : (lastError ?? this.lastError),
    );
  }
}

/// Dedicated notifier for log output, throttled to ~10 Hz so high-frequency
/// stdout/D-Bus messages never trigger full-app rebuilds.
class LogNotifier extends ChangeNotifier {
  static const int maxLineLength = 4096;

  static String _capLine(String s) =>
      s.length <= maxLineLength ? s : '${s.substring(0, maxLineLength)}…';
  final List<LogEntry> _entries = [];
  Timer? _throttleTimer;
  bool _dirty = false;
  bool _disposed = false;

  List<LogEntry> get entries => _entries;
  bool get isEmpty => _entries.isEmpty;
  int get length => _entries.length;

  void append(
    LogStream stream,
    String text, {
    bool replaceLast = false,
    bool immediate = false,
  }) {
    final entry = LogEntry(
      timestamp: DateTime.now(),
      stream: stream,
      text: _capLine(InputValidator.sanitizeLogLine(text)),
    );
    if (replaceLast &&
        _entries.isNotEmpty &&
        _entries.last.stream == stream) {
      _entries[_entries.length - 1] = entry;
    } else {
      _entries.add(entry);
      if (_entries.length > 2000) {
        _entries.removeRange(0, _entries.length - 2000);
      }
    }
    if (immediate) {
      _flushNow();
    } else {
      _scheduleNotify();
    }
  }

  void clear() {
    _entries.clear();
    _flushNow();
  }

  void _scheduleNotify() {
    if (_disposed) return;
    _dirty = true;
    if (_throttleTimer != null) return;
    _throttleTimer = Timer(const Duration(milliseconds: 100), () {
      _throttleTimer = null;
      if (_dirty && !_disposed) {
        _dirty = false;
        notifyListeners();
      }
    });
  }

  void _flushNow() {
    _throttleTimer?.cancel();
    _throttleTimer = null;
    _dirty = false;
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _throttleTimer?.cancel();
    super.dispose();
  }
}

class AppController extends ChangeNotifier {
  AppController({required this.backend}) {
    _statusSignalSub = backend.statusChanges.listen((_) {
      refreshStatus(silent: true);
    });
  }

  final SystemBackend backend;

  /// Dedicated notifiers so log lines and progress ticks don't rebuild the app.
  final LogNotifier logNotifier = LogNotifier();
  final ValueNotifier<OperationState> operationNotifier =
      ValueNotifier<OperationState>(const OperationState());
  final ValueNotifier<OperationProgress?> progressNotifier =
      ValueNotifier<OperationProgress?>(null);

  OstreeStatus? status;
  bool loadingStatus = false;
  String? statusError;
  bool _disposed = false;
  bool _statusRefreshInFlight = false;
  bool _statusRefreshQueued = false;

  List<String> kargs = const [];
  bool loadingKargs = false;
  String? kargsError;

  List<PackageDiffEntry> diffEntries = const [];
  bool loadingDiff = false;
  String? diffError;
  String? diffFromCommit;
  String? diffToCommit;
  bool _diffLoadedOnce = false;

  List<AutoUpdateTimer> timers = const [];
  bool loadingTimers = false;
  String? timersError;

  UupdStatus uupdStatus = const UupdStatus(
    available: false,
    canRunPasswordless: false,
  );
  bool loadingUupd = false;

  List<GhcrTag> ghcrTags = const [];
  bool loadingTags = false;
  String? tagsError;
  String? loadedTagsRepo;

  bool pendingRebootPrompt = false;

  String? checkUpdateOutput;
  DateTime? lastCheckedAt;
  bool? lastCheckFoundUpdate;

  Timer? _fallbackPollTimer;
  StreamSubscription<void>? _statusSignalSub;
  bool _cancelRequested = false;

  bool get isDemoMode => backend.isDemoMode;
  String get activeBackendLabel => backend.activeBackendLabel;

  List<LogEntry> get logs => logNotifier.entries;
  bool get isRunningOperation => operationNotifier.value.isRunning;
  String? get activeOperationLabel => operationNotifier.value.label;
  String? get lastOperationError => operationNotifier.value.lastError;

  /// Startup loads only fast, essential state. GHCR tags and package diffs are
  /// loaded lazily when their pages open.
  Future<void> initialize() async {
    await Future.wait([
      refreshStatus(),
      refreshKargs(),
      refreshTimers(),
      refreshUupdStatus(),
    ]);
  }

  Future<void> ensureDiffLoaded() async {
    if (_diffLoadedOnce || loadingDiff) return;
    await refreshDiff();
  }

  Future<void> ensureRegistryTagsLoaded() async {
    if (loadingTags) return;
    await refreshRegistryTags();
  }

  Future<void> refreshStatus({bool silent = false}) async {
    if (_statusRefreshInFlight) {
      _statusRefreshQueued = true;
      return;
    }
    _statusRefreshInFlight = true;

    if (!silent) {
      loadingStatus = true;
      statusError = null;
      notifyListeners();
    }
    try {
      final next = await backend.fetchStatus();
      final unchanged = silent &&
          statusError == null &&
          status != null &&
          status!.signature == next.signature;
      status = next;
      statusError = null;
      if (!unchanged) {
        if (!silent) loadingStatus = false;
        notifyListeners();
      }
    } catch (e) {
      statusError = e.toString();
      if (!silent) {
        logNotifier.append(LogStream.error, 'Status refresh failed: $e');
        loadingStatus = false;
      }
      notifyListeners();
    } finally {
      _statusRefreshInFlight = false;
      if (!silent && loadingStatus) {
        loadingStatus = false;
        notifyListeners();
      }
      if (_statusRefreshQueued && !_disposed) {
        _statusRefreshQueued = false;
        unawaited(refreshStatus(silent: true));
      }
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

  Future<void> refreshUupdStatus() async {
    loadingUupd = true;
    notifyListeners();
    try {
      uupdStatus = await backend.fetchUupdStatus();
    } catch (_) {
      uupdStatus = const UupdStatus(available: false, canRunPasswordless: false);
    } finally {
      loadingUupd = false;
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
      _diffLoadedOnce = true;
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
    final joined = outputLines.join('\n');
    final hasAvail = joined.contains('AvailableUpdate:') ||
        (status?.hasCachedUpdate ?? false);
    lastCheckFoundUpdate = ok ? hasAvail : null;
    checkUpdateOutput = outputLines.isEmpty
        ? (ok ? 'No updates available (system is up to date).' : lastOperationError)
        : joined;
    lastCheckedAt = DateTime.now();
    notifyListeners();
    return ok;
  }

  Future<bool> runUupd() async {
    final spec = uupdStatus.canRunPasswordless
        ? OstreeCommands.uupdManualService
        : OstreeCommands.uupdDirect;
    final ok = await executeOperation(spec);
    await refreshUupdStatus();
    return ok;
  }

  Future<void> cancelOperation() async {
    if (!isRunningOperation || operationNotifier.value.cancelling) return;
    _cancelRequested = true;
    operationNotifier.value = operationNotifier.value.copyWith(cancelling: true);
    logNotifier.append(LogStream.info, 'Cancelling operation...', immediate: true);
    await backend.cancelActiveOperation();
  }

  Future<bool> executeOperation(
    CommandSpec spec, {
    void Function(String line)? onLine,
    bool refreshAfter = true,
  }) async {
    if (isRunningOperation) {
      final running = activeOperationLabel ?? 'another operation';
      logNotifier.append(
        LogStream.info,
        'Skipped "${spec.description}": already running "$running".',
        immediate: true,
      );
      return false;
    }

    _cancelRequested = false;
    operationNotifier.value = OperationState(
      isRunning: true,
      label: spec.description,
    );
    progressNotifier.value = OperationProgress(label: spec.description);
    logNotifier.append(
      LogStream.command,
      '\$ ${spec.displayCommand}',
      immediate: true,
    );

    // Only poll slowly if push D-Bus PropertiesChanged signals aren't attached.
    _fallbackPollTimer?.cancel();
    if (!backend.hasPushStatusUpdates) {
      _fallbackPollTimer = Timer.periodic(
        const Duration(seconds: 15),
        (_) => refreshStatus(silent: true),
      );
    }

    var exitCode = -1;
    String? lastStderr;

    try {
      await for (final chunk in backend.runCommand(spec)) {
        if (chunk.line != null) {
          logNotifier.append(
            chunk.isError ? LogStream.stderr : LogStream.stdout,
            chunk.line!,
            replaceLast: chunk.replaceLastLine,
          );
          if (chunk.isError) lastStderr = chunk.line!;
          onLine?.call(chunk.line!);
        }
        if (chunk.progressPercent != null || chunk.progressLabel != null) {
          progressNotifier.value = OperationProgress(
            percent: chunk.progressPercent ?? progressNotifier.value?.percent,
            label: chunk.progressLabel ?? progressNotifier.value?.label,
          );
        }
        if (chunk.isExit) {
          exitCode = chunk.exitCode!;
        }
      }
    } catch (e) {
      exitCode = 1;
      lastStderr = e.toString();
      logNotifier.append(LogStream.error, 'Operation error: $e', immediate: true);
    } finally {
      _fallbackPollTimer?.cancel();
      _fallbackPollTimer = null;
      progressNotifier.value = null;
    }

    // Always report the real outcome: if exitCode == 0, the change was
    // applied even if Cancel arrived too late.
    final succeeded = exitCode == 0;
    if (succeeded) {
      operationNotifier.value = const OperationState();
      logNotifier.append(
        LogStream.success,
        _cancelRequested
            ? 'Completed before cancel took effect: ${spec.description} (exit 0)'
            : 'Completed: ${spec.description} (exit 0)',
        immediate: true,
      );
      if (spec.stagesDeployment) {
        pendingRebootPrompt = true;
        notifyListeners();
      }
    } else {
      final errSummary = OstreeCommands.formatExitCodeError(
        exitCode,
        lastStderr: lastStderr,
        wasCancelled: _cancelRequested,
      );
      operationNotifier.value = OperationState(lastError: errSummary);
      logNotifier.append(
        LogStream.error,
        _cancelRequested
            ? 'Cancelled: ${spec.description}'
            : 'Failed (${spec.description}): $errSummary (exit $exitCode)',
        immediate: true,
      );
    }

    if (refreshAfter) {
      await refreshStatus(silent: true);
      if (TrustedBinaries.basename(spec.executable) == 'rpm-ostree' &&
          spec.args.isNotEmpty &&
          spec.args.first == 'kargs') {
        await refreshKargs();
      } else if (TrustedBinaries.basename(spec.executable) == 'systemctl' &&
          spec.args.isNotEmpty &&
          (spec.args.first == 'enable' || spec.args.first == 'disable')) {
        await refreshTimers();
      } else if (succeeded && spec.stagesDeployment && _diffLoadedOnce) {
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
    logNotifier.clear();
  }

  @override
  void dispose() {
    _disposed = true;
    _fallbackPollTimer?.cancel();
    _statusSignalSub?.cancel();
    logNotifier.dispose();
    operationNotifier.dispose();
    progressNotifier.dispose();
    backend.dispose();
    super.dispose();
  }
}
