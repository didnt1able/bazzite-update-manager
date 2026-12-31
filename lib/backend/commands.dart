import '../models/ostree_models.dart';
import 'input_validator.dart';

class OstreeCommands {
  static const CommandSpec statusJson = CommandSpec(
    executable: 'rpm-ostree',
    args: ['status', '--json'],
    privileged: false,
    description: 'Fetch rpm-ostree deployment status',
  );

  static CommandSpec pin(int index) {
    final valid = InputValidator.validateDeploymentIndex(index);
    return CommandSpec(
      executable: TrustedBinaries.ostree,
      args: ['admin', 'pin', '$valid'],
      privileged: true,
      description: 'Pin deployment #$valid',
    );
  }

  static CommandSpec unpin(int index) {
    final valid = InputValidator.validateDeploymentIndex(index);
    return CommandSpec(
      executable: TrustedBinaries.ostree,
      args: ['admin', 'pin', '--unpin', '$valid'],
      privileged: true,
      description: 'Unpin deployment #$valid',
    );
  }

  static CommandSpec checkUpdates({bool preview = true}) => CommandSpec(
        executable: 'rpm-ostree',
        args: ['upgrade', preview ? '--preview' : '--check'],
        privileged: false,
        description: preview
            ? 'Preview available system updates'
            : 'Check for available system updates',
      );

  static const CommandSpec refreshMd = CommandSpec(
    executable: 'rpm-ostree',
    args: ['refresh-md'],
    privileged: false,
    description: 'Refresh rpm-ostree metadata',
  );

  static const CommandSpec upgrade = CommandSpec(
    executable: 'rpm-ostree',
    args: ['upgrade'],
    privileged: true,
    description: 'Upgrade Bazzite OS deployment',
    stagesDeployment: true,
  );

  static const CommandSpec rollback = CommandSpec(
    executable: 'rpm-ostree',
    args: ['rollback'],
    privileged: true,
    description: 'Rollback to previous deployment',
    stagesDeployment: true,
  );

  static const CommandSpec cleanupPending = CommandSpec(
    executable: 'rpm-ostree',
    args: ['cleanup', '-p'],
    privileged: true,
    description: 'Cancel pending/staged deployment',
  );

  static const CommandSpec cleanupRollback = CommandSpec(
    executable: 'rpm-ostree',
    args: ['cleanup', '-r'],
    privileged: true,
    description: 'Remove rollback deployments',
  );

  static const CommandSpec cleanupMetadata = CommandSpec(
    executable: 'rpm-ostree',
    args: ['cleanup', '-m'],
    privileged: true,
    description: 'Clean cached rpm-ostree metadata',
  );

  static const CommandSpec cleanupBase = CommandSpec(
    executable: 'rpm-ostree',
    args: ['cleanup', '-b'],
    privileged: true,
    description: 'Clean temporary base files',
  );

  /// Passwordless uupd run via systemd unit allowed by uupd.rules polkit rule.
  static const CommandSpec uupdManualService = CommandSpec(
    executable: 'systemctl',
    args: ['start', 'uupd-manual.service'],
    privileged: false,
    description: 'Update everything (uupd)',
    stagesDeployment: true,
  );

  /// Fallback uupd run when uupd-manual.service is unavailable.
  static const CommandSpec uupdDirect = CommandSpec(
    executable: 'uupd',
    args: [],
    privileged: true,
    description: 'Update everything (uupd)',
    stagesDeployment: true,
  );

  static String buildImageRef({
    required String transport,
    required String registry,
    required String repository,
    required String tag,
  }) {
    final reg = InputValidator.validateRegistry(registry);
    final repo = InputValidator.validateRepository(repository);
    final validTag = InputValidator.validateTag(tag);
    final normTransport =
        transport.endsWith('://') || transport.endsWith(':')
            ? transport
            : '$transport://';
    final built = '$normTransport$reg/$repo:$validTag';
    return InputValidator.validateImageRef(built);
  }

  static CommandSpec rebase(String imageRef) {
    final validRef = InputValidator.validateImageRef(imageRef);
    return CommandSpec(
      executable: TrustedBinaries.rpmOstree,
      args: ['rebase', '--', validRef],
      privileged: true,
      description: 'Rebase to $validRef',
      stagesDeployment: true,
    );
  }

  static CommandSpec dbDiff({String? fromCommit, String? toCommit}) {
    final args = <String>['db', 'diff'];
    if (fromCommit != null &&
        fromCommit.isNotEmpty &&
        toCommit != null &&
        toCommit.isNotEmpty) {
      args.addAll([
        '--',
        InputValidator.validateCommitHash(fromCommit),
        InputValidator.validateCommitHash(toCommit),
      ]);
    }
    return CommandSpec(
      executable: TrustedBinaries.rpmOstree,
      args: args,
      privileged: false,
      description: 'Compare packages between deployments',
    );
  }

  static CommandSpec installPackages(List<String> packages) {
    final clean = InputValidator.validatePackageList(packages);
    return CommandSpec(
      executable: TrustedBinaries.rpmOstree,
      args: ['install', '--', ...clean],
      privileged: true,
      description: 'Install layered package(s): ${clean.join(', ')}',
      stagesDeployment: true,
    );
  }

  static CommandSpec uninstallPackages(List<String> packages) {
    final clean = InputValidator.validatePackageList(packages);
    return CommandSpec(
      executable: TrustedBinaries.rpmOstree,
      args: ['uninstall', '--', ...clean],
      privileged: true,
      description: 'Uninstall layered package(s): ${clean.join(', ')}',
      stagesDeployment: true,
    );
  }

  static CommandSpec overrideRemove(List<String> packages) {
    final clean = InputValidator.validatePackageList(packages);
    return CommandSpec(
      executable: TrustedBinaries.rpmOstree,
      args: ['override', 'remove', '--', ...clean],
      privileged: true,
      description: 'Remove base package(s): ${clean.join(', ')}',
      stagesDeployment: true,
    );
  }

  static CommandSpec overrideReset(List<String> packages) {
    final clean = InputValidator.validatePackageList(packages);
    return CommandSpec(
      executable: TrustedBinaries.rpmOstree,
      args: ['override', 'reset', '--', ...clean],
      privileged: true,
      description: 'Reset package override(s): ${clean.join(', ')}',
      stagesDeployment: true,
    );
  }

  static const CommandSpec resetOverrides = CommandSpec(
    executable: 'rpm-ostree',
    args: ['override', 'reset', '--all'],
    privileged: true,
    description: 'Reset all base package overrides',
    stagesDeployment: true,
  );

  static const CommandSpec resetAllPackages = CommandSpec(
    executable: 'rpm-ostree',
    args: ['reset'],
    privileged: true,
    description: 'Reset all layered packages and overrides',
    stagesDeployment: true,
  );

  static const CommandSpec getKargs = CommandSpec(
    executable: 'rpm-ostree',
    args: ['kargs'],
    privileged: false,
    description: 'Read kernel arguments',
  );

  static CommandSpec appendKarg(String arg) {
    final valid = InputValidator.validateKarg(arg);
    return CommandSpec(
      executable: TrustedBinaries.rpmOstree,
      args: ['kargs', '--append=$valid'],
      privileged: true,
      description: 'Append kernel argument: $valid',
      stagesDeployment: true,
    );
  }

  static CommandSpec deleteKarg(String arg) {
    final valid = InputValidator.validateKarg(arg);
    return CommandSpec(
      executable: TrustedBinaries.rpmOstree,
      args: ['kargs', '--delete=$valid'],
      privileged: true,
      description: 'Delete kernel argument: $valid',
      stagesDeployment: true,
    );
  }

  /// Replaces a kernel argument.
  /// If [oldArg] and [newArg] share the same key (e.g. foo=1 -> foo=2) and
  /// neither value contains '=', uses `--replace=foo=1=2`. Otherwise uses
  /// `--delete=oldArg --append=newArg`.
  static CommandSpec replaceKarg(String oldArg, String newArg) {
    final o = InputValidator.validateKarg(oldArg);
    final n = InputValidator.validateKarg(newArg);
    final oEq = o.indexOf('=');
    final nEq = n.indexOf('=');
    if (oEq > 0 && nEq > 0 && o.substring(0, oEq) == n.substring(0, nEq)) {
      final key = o.substring(0, oEq);
      final oldVal = o.substring(oEq + 1);
      final newVal = n.substring(nEq + 1);
      if (!oldVal.contains('=') && !newVal.contains('=')) {
        return CommandSpec(
          executable: TrustedBinaries.rpmOstree,
          args: ['kargs', '--replace=$key=$oldVal=$newVal'],
          privileged: true,
          description: 'Replace kernel argument $o with $n',
          stagesDeployment: true,
        );
      }
    }
    return CommandSpec(
      executable: TrustedBinaries.rpmOstree,
      args: ['kargs', '--delete=$o', '--append=$n'],
      privileged: true,
      description: 'Replace kernel argument $o with $n',
      stagesDeployment: true,
    );
  }

  static CommandSpec setTimerEnabled(String unitName, bool enable) {
    final validUnit = InputValidator.validateTimerUnit(unitName);
    return CommandSpec(
      executable: TrustedBinaries.systemctl,
      args: [enable ? 'enable' : 'disable', '--now', '--', validUnit],
      privileged: true,
      description: '${enable ? 'Enable' : 'Disable'} $validUnit',
    );
  }

  static const CommandSpec reboot = CommandSpec(
    executable: 'systemctl',
    args: ['reboot'],
    privileged: false,
    description: 'Reboot system now',
  );

  /// Maps well-known pkexec/shell exit codes to human-friendly messages.
  static String formatExitCodeError(
    int exitCode, {
    String? lastStderr,
    bool wasCancelled = false,
  }) {
    if (wasCancelled) return 'Operation cancelled';
    if (exitCode == 126) return 'Authentication dismissed';
    if (exitCode == 127) {
      if (lastStderr != null && lastStderr.trim().isNotEmpty) {
        return 'Not authorized or command could not run: ${lastStderr.trim()}';
      }
      return 'Not authorized or command could not run';
    }
    if (lastStderr != null && lastStderr.trim().isNotEmpty) {
      return lastStderr.trim();
    }
    return 'Command exited with code $exitCode';
  }

  /// Parses the single batched systemctl show output for uupd.timer and
  /// rpm-ostreed-automatic.timer.
  static List<AutoUpdateTimer> parseSystemctlShowTimers(String raw) {
    const metadata = <String, ({String displayName, String description})>{
      'uupd.timer': (
        displayName: 'Universal Update (uupd)',
        description:
            'Bazzite automatic update timer (system, Flatpaks, Distrobox, Brew)',
      ),
      'rpm-ostreed-automatic.timer': (
        displayName: 'rpm-ostreed Automatic Updates',
        description: 'Built-in rpm-ostree automatic staging timer',
      ),
    };

    final byUnit = <String, Map<String, String>>{};
    var current = <String, String>{};

    void commitCurrent() {
      final id = current['Id'];
      if (id != null && id.isNotEmpty) {
        byUnit[id] = current;
      }
      current = <String, String>{};
    }

    for (final rawLine in raw.split('\n')) {
      final line = rawLine.trim();
      if (line.isEmpty) {
        commitCurrent();
        continue;
      }
      final eq = line.indexOf('=');
      if (eq <= 0) continue;
      final key = line.substring(0, eq);
      final val = line.substring(eq + 1);
      if (key == 'Id' && current.isNotEmpty) {
        commitCurrent();
      }
      current[key] = val;
    }
    commitCurrent();

    final results = <AutoUpdateTimer>[];
    for (final entry in metadata.entries) {
      final props = byUnit[entry.key];
      final loadState = props?['LoadState'] ?? 'not-found';
      final exists = loadState != 'not-found' && loadState.isNotEmpty;
      final unitFileState = props?['UnitFileState'] ?? '';
      final activeState = props?['ActiveState'] ?? '';
      final nextRaw = props?['NextElapseUSecRealtime'] ?? '';
      final nextRun = (nextRaw.isNotEmpty && nextRaw != 'n/a' && nextRaw != '0')
          ? nextRaw
          : null;

      results.add(
        AutoUpdateTimer(
          unitName: entry.key,
          displayName: entry.value.displayName,
          description: entry.value.description,
          exists: exists,
          enabled: exists &&
              (unitFileState == 'enabled' || unitFileState == 'static'),
          active: exists && activeState == 'active',
          nextRun: nextRun,
        ),
      );
    }
    return results;
  }

  /// Parses whitespace-separated kernel arguments while preserving quoted tokens.
  static List<String> parseKargs(String raw) {
    final result = <String>[];
    final buf = StringBuffer();
    String? quote;
    for (var i = 0; i < raw.length; i++) {
      final ch = raw[i];
      if (quote != null) {
        buf.write(ch);
        if (ch == quote) quote = null;
      } else if (ch == '"' || ch == "'") {
        quote = ch;
        buf.write(ch);
      } else if (ch == ' ' || ch == '\t' || ch == '\n' || ch == '\r') {
        if (buf.isNotEmpty) {
          result.add(buf.toString());
          buf.clear();
        }
      } else {
        buf.write(ch);
      }
    }
    if (buf.isNotEmpty) {
      result.add(buf.toString());
    }
    return result;
  }

  /// Parses rpm-ostree db diff or rpm-ostree status -v package diff sections.
  static List<PackageDiffEntry> parseDbDiff(String output) {
    final entries = <PackageDiffEntry>[];
    PackageChangeType? current;

    for (final rawLine in output.split('\n')) {
      final trimmed = rawLine.trim();
      if (trimmed.isEmpty) continue;

      if (trimmed.startsWith('Upgraded:')) {
        current = PackageChangeType.upgraded;
        final rest = trimmed.substring('Upgraded:'.length).trim();
        if (rest.isNotEmpty) _addEntry(entries, current, rest);
        continue;
      }
      if (trimmed.startsWith('Downgraded:')) {
        current = PackageChangeType.downgraded;
        final rest = trimmed.substring('Downgraded:'.length).trim();
        if (rest.isNotEmpty) _addEntry(entries, current, rest);
        continue;
      }
      if (trimmed.startsWith('Added:')) {
        current = PackageChangeType.added;
        final rest = trimmed.substring('Added:'.length).trim();
        if (rest.isNotEmpty) _addEntry(entries, current, rest);
        continue;
      }
      if (trimmed.startsWith('Removed:')) {
        current = PackageChangeType.removed;
        final rest = trimmed.substring('Removed:'.length).trim();
        if (rest.isNotEmpty) _addEntry(entries, current, rest);
        continue;
      }

      if (RegExp(r'^[●•*]?\s*[A-Za-z0-9-]+:').hasMatch(rawLine) &&
          !rawLine.startsWith('   ')) {
        current = null;
        continue;
      }
      if (trimmed.startsWith('ostree-') ||
          trimmed.startsWith('●') ||
          trimmed.startsWith('Digest:') ||
          trimmed.startsWith('Version:') ||
          trimmed.startsWith('Commit:') ||
          trimmed.startsWith('Pinned:') ||
          trimmed.startsWith('Staged:') ||
          trimmed.startsWith('StateRoot:') ||
          trimmed.startsWith('ostree diff commit')) {
        current = null;
        continue;
      }

      if (current != null) {
        _addEntry(entries, current, trimmed);
      }
    }

    return entries;
  }

  static void _addEntry(
    List<PackageDiffEntry> entries,
    PackageChangeType type,
    String line,
  ) {
    if (type == PackageChangeType.upgraded ||
        type == PackageChangeType.downgraded) {
      final arrowIdx = line.indexOf('->');
      if (arrowIdx != -1) {
        final left = line.substring(0, arrowIdx).trim();
        final right = line.substring(arrowIdx + 2).trim();
        final spaceIdx = left.indexOf(' ');
        if (spaceIdx != -1) {
          entries.add(
            PackageDiffEntry(
              name: left.substring(0, spaceIdx).trim(),
              changeType: type,
              oldVersion: left.substring(spaceIdx + 1).trim(),
              newVersion: right,
            ),
          );
          return;
        }
      }
    }
    final spaceIdx = line.indexOf(' ');
    if (spaceIdx != -1) {
      final name = line.substring(0, spaceIdx).trim();
      final ver = line.substring(spaceIdx + 1).trim();
      entries.add(
        PackageDiffEntry(
          name: name,
          changeType: type,
          oldVersion: type == PackageChangeType.removed ? ver : null,
          newVersion: type == PackageChangeType.added ? ver : null,
        ),
      );
    } else {
      entries.add(PackageDiffEntry(name: line, changeType: type));
    }
  }
}

/// Splits raw process stdout/stderr text on both newline and carriage return,
/// collapsing carriage-return progress-bar redraws into in-place replacements.
class LineProgressSplitter {
  final StringBuffer _buf = StringBuffer();
  bool _lastEndedWithCr = false;
  bool _nextReplacesLast = false;

  List<({String line, bool replaceLast})> add(String chunk) {
    final out = <({String line, bool replaceLast})>[];
    for (var i = 0; i < chunk.length; i++) {
      final c = chunk.codeUnitAt(i);
      if (c == 0x0D /* CR */) {
        final text = _buf.toString();
        _buf.clear();
        if (text.isNotEmpty) {
          out.add((line: text, replaceLast: _nextReplacesLast));
          _nextReplacesLast = true;
        }
        _lastEndedWithCr = true;
      } else if (c == 0x0A /* LF */) {
        if (_lastEndedWithCr && _buf.isEmpty) {
          _lastEndedWithCr = false;
          _nextReplacesLast = false;
          continue;
        }
        final text = _buf.toString();
        _buf.clear();
        out.add((line: text, replaceLast: _nextReplacesLast));
        _lastEndedWithCr = false;
        _nextReplacesLast = false;
      } else {
        _lastEndedWithCr = false;
        _buf.writeCharCode(c);
      }
    }
    return out;
  }

  List<({String line, bool replaceLast})> flush() {
    if (_buf.isEmpty) return const [];
    final text = _buf.toString();
    _buf.clear();
    final replace = _nextReplacesLast;
    _nextReplacesLast = false;
    _lastEndedWithCr = false;
    return [(line: text, replaceLast: replace)];
  }
}
