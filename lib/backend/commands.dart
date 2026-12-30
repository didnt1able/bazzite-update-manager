import '../models/ostree_models.dart';

class OstreeCommands {
  static const CommandSpec statusJson = CommandSpec(
    executable: 'rpm-ostree',
    args: ['status', '--json'],
    privileged: false,
    description: 'Fetch rpm-ostree deployment status',
  );

  static CommandSpec pin(int index) => CommandSpec(
        executable: 'ostree',
        args: ['admin', 'pin', '$index'],
        privileged: true,
        description: 'Pin deployment #$index',
      );

  static CommandSpec unpin(int index) => CommandSpec(
        executable: 'ostree',
        args: ['admin', 'pin', '--unpin', '$index'],
        privileged: true,
        description: 'Unpin deployment #$index',
      );

  static CommandSpec checkUpdates({bool preview = true}) => CommandSpec(
        executable: 'rpm-ostree',
        args: ['upgrade', preview ? '--preview' : '--check'],
        privileged: false,
        description: preview
            ? 'Preview available system updates'
            : 'Check for available system updates',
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

  static String buildImageRef({
    required String transport,
    required String registry,
    required String repository,
    required String tag,
  }) {
    final normTransport =
        transport.endsWith('://') ? transport : '$transport://';
    return '$normTransport$registry/$repository:$tag';
  }

  static CommandSpec rebase(String imageRef) => CommandSpec(
        executable: 'rpm-ostree',
        args: ['rebase', imageRef.trim()],
        privileged: true,
        description: 'Rebase to ${imageRef.trim()}',
        stagesDeployment: true,
      );

  static CommandSpec dbDiff({String? fromCommit, String? toCommit}) {
    final args = <String>['db', 'diff'];
    if (fromCommit != null &&
        fromCommit.isNotEmpty &&
        toCommit != null &&
        toCommit.isNotEmpty) {
      args.addAll([fromCommit, toCommit]);
    }
    return CommandSpec(
      executable: 'rpm-ostree',
      args: args,
      privileged: false,
      description: 'Compare packages between deployments',
    );
  }

  static CommandSpec installPackages(List<String> packages) {
    final clean =
        packages.map((p) => p.trim()).where((p) => p.isNotEmpty).toList();
    return CommandSpec(
      executable: 'rpm-ostree',
      args: ['install', ...clean],
      privileged: true,
      description: 'Install layered package(s): ${clean.join(', ')}',
      stagesDeployment: true,
    );
  }

  static CommandSpec uninstallPackages(List<String> packages) {
    final clean =
        packages.map((p) => p.trim()).where((p) => p.isNotEmpty).toList();
    return CommandSpec(
      executable: 'rpm-ostree',
      args: ['uninstall', ...clean],
      privileged: true,
      description: 'Uninstall layered package(s): ${clean.join(', ')}',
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

  static const CommandSpec getKargs = CommandSpec(
    executable: 'rpm-ostree',
    args: ['kargs'],
    privileged: false,
    description: 'Read kernel arguments',
  );

  static CommandSpec appendKarg(String arg) => CommandSpec(
        executable: 'rpm-ostree',
        args: ['kargs', '--append=${arg.trim()}'],
        privileged: true,
        description: 'Append kernel argument: ${arg.trim()}',
        stagesDeployment: true,
      );

  static CommandSpec deleteKarg(String arg) => CommandSpec(
        executable: 'rpm-ostree',
        args: ['kargs', '--delete=${arg.trim()}'],
        privileged: true,
        description: 'Delete kernel argument: ${arg.trim()}',
        stagesDeployment: true,
      );

  /// Replaces a kernel argument.
  /// If [oldArg] and [newArg] share the same key (e.g. foo=1 -> foo=2), uses
  /// `--replace=foo=1=2`. Otherwise uses `--delete=<oldArg> --append=<newArg>`.
  static CommandSpec replaceKarg(String oldArg, String newArg) {
    final o = oldArg.trim();
    final n = newArg.trim();
    final oEq = o.indexOf('=');
    final nEq = n.indexOf('=');
    if (oEq > 0 && nEq > 0 && o.substring(0, oEq) == n.substring(0, nEq)) {
      final key = o.substring(0, oEq);
      final oldVal = o.substring(oEq + 1);
      final newVal = n.substring(nEq + 1);
      return CommandSpec(
        executable: 'rpm-ostree',
        args: ['kargs', '--replace=$key=$oldVal=$newVal'],
        privileged: true,
        description: 'Replace kernel argument $o with $n',
        stagesDeployment: true,
      );
    }
    return CommandSpec(
      executable: 'rpm-ostree',
      args: ['kargs', '--delete=$o', '--append=$n'],
      privileged: true,
      description: 'Replace kernel argument $o with $n',
      stagesDeployment: true,
    );
  }

  static CommandSpec setTimerEnabled(String unitName, bool enable) =>
      CommandSpec(
        executable: 'systemctl',
        args: [enable ? 'enable' : 'disable', '--now', unitName],
        privileged: true,
        description: '${enable ? 'Enable' : 'Disable'} $unitName',
      );

  static const CommandSpec reboot = CommandSpec(
    executable: 'systemctl',
    args: ['reboot'],
    privileged: false,
    description: 'Reboot system now',
  );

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

  /// Parses `rpm-ostree db diff` or `rpm-ostree status -v` package diff sections.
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

      // Stop if we hit a new non-diff field header (e.g. in status -v)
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
    // Added or Removed: "<pkg> <version>" or "<pkg>-<version>"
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
