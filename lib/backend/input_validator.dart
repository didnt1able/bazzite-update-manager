/// Centralised strict input validation, binary path resolution, and log
/// sanitization for Bazzite Update Manager.
///
/// Every user-supplied or network-supplied string must pass validation here
/// before being passed to `rpm-ostree`, `ostree`, `systemctl`, `pkexec`,
/// D-Bus, or HTTP requests.
class TrustedBinaries {
  TrustedBinaries._();

  static const String pkexec = '/usr/bin/pkexec';
  static const String rpmOstree = '/usr/bin/rpm-ostree';
  static const String ostree = '/usr/bin/ostree';
  static const String systemctl = '/usr/bin/systemctl';
  static const String journalctl = '/usr/bin/journalctl';
  static const String uupd = '/usr/bin/uupd';

  static const Map<String, String> _known = {
    'pkexec': pkexec,
    'rpm-ostree': rpmOstree,
    'ostree': ostree,
    'systemctl': systemctl,
    'journalctl': journalctl,
    'uupd': uupd,
  };

  /// Resolves a logical binary name (or already-absolute path under /usr/bin)
  /// to a trusted absolute path, preventing PATH hijacking.
  static String resolve(String executable) {
    final trimmed = executable.trim();
    if (_known.containsKey(trimmed)) {
      return _known[trimmed]!;
    }
    if (_known.values.contains(trimmed)) {
      return trimmed;
    }
    throw ArgumentError.value(
      executable,
      'executable',
      'Untrusted executable path',
    );
  }

  /// Returns the logical basename of a trusted executable (e.g. 'rpm-ostree').
  static String basename(String executable) {
    final idx = executable.lastIndexOf('/');
    return idx >= 0 ? executable.substring(idx + 1) : executable;
  }
}

class InputValidator {
  InputValidator._();

  static const int maxDeploymentIndex = 100;
  static const int maxPackageNameLength = 256;
  static const int maxImageRefLength = 512;
  static const int maxKargLength = 512;

  static const Set<String> allowedTimerUnits = {
    'uupd.timer',
    'rpm-ostreed-automatic.timer',
  };

  static const List<String> allowedImageTransports = [
    'ostree-image-signed:docker://',
    'ostree-unverified-image:docker://',
    'ostree-unverified-registry:',
    'ostree-remote-image:',
    'docker://',
  ];

  static final RegExp _controlChars = RegExp(r'[\x00-\x1F\x7F]');
  static final RegExp _whitespace = RegExp(r'\s');
  static final RegExp _packageNameRe =
      RegExp(r'^[A-Za-z0-9][A-Za-z0-9._+:~^/@-]*$');
  static final RegExp _registryRe = RegExp(
    r'^[A-Za-z0-9](?:[A-Za-z0-9.-]*[A-Za-z0-9])?(?::[0-9]{1,5})?$',
  );
  static final RegExp _repositoryRe =
      RegExp(r'^[a-z0-9]+(?:[._/-][a-z0-9]+)*$');
  static final RegExp _tagRe = RegExp(r'^[A-Za-z0-9_][A-Za-z0-9._-]{0,127}$');
  static final RegExp _digestRe = RegExp(r'^sha256:[0-9a-fA-F]{64}$');
  static final RegExp _commitRe = RegExp(r'^[0-9a-fA-F]{6,64}$');
  static final RegExp _kargKeyRe = RegExp(r'^[A-Za-z0-9_][A-Za-z0-9_.:/-]*$');
  static final RegExp _ansiEscapeRe =
      RegExp(r'\x1B\[[0-9;?]*[ -/]*[@-~]|\x1B\][^\x07]*\x07');
  static final RegExp _bearerRe =
      RegExp(r'(Bearer\s+)[A-Za-z0-9._~+/-]+=*', caseSensitive: false);
  static final RegExp _authHeaderRe =
      RegExp(r'(Authorization\s*:\s*)[^\r\n]+', caseSensitive: false);

  /// Validates an OSTree deployment index for `ostree admin pin`.
  static int validateDeploymentIndex(int index) {
    if (index < 0 || index > maxDeploymentIndex) {
      throw ArgumentError.value(
        index,
        'index',
        'Deployment index must be between 0 and $maxDeploymentIndex',
      );
    }
    return index;
  }

  /// Validates a single RPM package name / spec, rejecting option injection
  /// (leading '-'), whitespace, control characters, and path traversal.
  static String validatePackageName(String raw) {
    final pkg = raw.trim();
    if (pkg.isEmpty) {
      throw ArgumentError('Package name cannot be empty');
    }
    if (pkg.length > maxPackageNameLength) {
      throw ArgumentError('Package name is too long (max $maxPackageNameLength chars)');
    }
    if (pkg.startsWith('-')) {
      throw ArgumentError('Package name cannot start with "-": $pkg');
    }
    if (_controlChars.hasMatch(pkg) || _whitespace.hasMatch(pkg)) {
      throw ArgumentError('Package name contains invalid whitespace or control characters');
    }
    if (pkg.contains('..')) {
      throw ArgumentError('Package name cannot contain ".."');
    }
    if (!_packageNameRe.hasMatch(pkg)) {
      throw ArgumentError('Invalid package name: $pkg');
    }
    return pkg;
  }

  /// Validates a list of RPM package names (must contain at least one).
  static List<String> validatePackageList(List<String> packages) {
    final cleaned = <String>[];
    for (final raw in packages) {
      final trimmed = raw.trim();
      if (trimmed.isEmpty) continue;
      cleaned.add(validatePackageName(trimmed));
    }
    if (cleaned.isEmpty) {
      throw ArgumentError('At least one valid package name is required');
    }
    return List<String>.unmodifiable(cleaned);
  }

  /// Validates an OCI registry hostname (optional :port).
  static String validateRegistry(String raw) {
    final reg = raw.trim();
    if (reg.isEmpty || reg.length > 255) {
      throw ArgumentError('Registry hostname is empty or too long');
    }
    if (reg.contains('..') || reg.contains('/') || reg.contains('@')) {
      throw ArgumentError('Invalid registry hostname: $reg');
    }
    if (!_registryRe.hasMatch(reg)) {
      throw ArgumentError('Invalid registry hostname: $reg');
    }
    return reg;
  }

  /// Validates an OCI repository path (e.g. `ublue-os/bazzite-nvidia`).
  static String validateRepository(String raw) {
    final repo = raw.trim();
    if (repo.isEmpty || repo.length > 256) {
      throw ArgumentError('Repository name is empty or too long');
    }
    if (repo.contains('..') || repo.startsWith('/') || repo.endsWith('/')) {
      throw ArgumentError('Invalid repository path: $repo');
    }
    if (!_repositoryRe.hasMatch(repo)) {
      throw ArgumentError('Invalid repository path: $repo');
    }
    return repo;
  }

  /// Validates an OCI image tag (e.g. `stable`, `unstable-43.20261229.1`).
  static String validateTag(String raw) {
    final tag = raw.trim();
    if (tag.isEmpty || tag.startsWith('-')) {
      throw ArgumentError('Invalid image tag: $tag');
    }
    if (!_tagRe.hasMatch(tag)) {
      throw ArgumentError('Invalid image tag: $tag');
    }
    return tag;
  }

  /// Validates a full rpm-ostree OCI/OSTree image reference before rebase.
  static String validateImageRef(String raw) {
    final ref = raw.trim();
    if (ref.isEmpty) {
      throw ArgumentError('Image reference cannot be empty');
    }
    if (ref.length > maxImageRefLength) {
      throw ArgumentError('Image reference is too long (max $maxImageRefLength chars)');
    }
    if (ref.startsWith('-')) {
      throw ArgumentError('Image reference cannot start with "-"');
    }
    if (_controlChars.hasMatch(ref) || _whitespace.hasMatch(ref)) {
      throw ArgumentError('Image reference cannot contain whitespace or control characters');
    }
    if (ref.contains('..')) {
      throw ArgumentError('Image reference cannot contain ".."');
    }

    String? matchedTransport;
    for (final transport in allowedImageTransports) {
      if (ref.startsWith(transport)) {
        matchedTransport = transport;
        break;
      }
    }
    if (matchedTransport == null) {
      throw ArgumentError(
        'Unsupported image transport. Use ostree-image-signed:docker://, '
        'ostree-unverified-image:docker://, or ostree-unverified-registry:.',
      );
    }

    final remainder = ref.substring(matchedTransport.length);
    if (remainder.isEmpty) {
      throw ArgumentError('Image reference is missing registry and repository');
    }

    // For ostree-remote-image:<remote>:docker://<reg>/<repo>:<tag>, strip remote prefix.
    var ociPart = remainder;
    if (matchedTransport == 'ostree-remote-image:') {
      final dockerIdx = ociPart.indexOf(':docker://');
      if (dockerIdx <= 0) {
        throw ArgumentError('Invalid ostree-remote-image reference');
      }
      final remote = ociPart.substring(0, dockerIdx);
      if (!RegExp(r'^[A-Za-z0-9._-]+$').hasMatch(remote)) {
        throw ArgumentError('Invalid OSTree remote name: $remote');
      }
      ociPart = ociPart.substring(dockerIdx + ':docker://'.length);
    }

    final slashIdx = ociPart.indexOf('/');
    if (slashIdx <= 0 || slashIdx == ociPart.length - 1) {
      throw ArgumentError('Image reference must include registry/repository');
    }
    final registry = ociPart.substring(0, slashIdx);
    validateRegistry(registry);

    var repoAndTag = ociPart.substring(slashIdx + 1);
    if (repoAndTag.contains('@')) {
      final atIdx = repoAndTag.indexOf('@');
      final digest = repoAndTag.substring(atIdx + 1);
      if (!_digestRe.hasMatch(digest)) {
        throw ArgumentError('Invalid OCI digest in image reference');
      }
      repoAndTag = repoAndTag.substring(0, atIdx);
    }

    final colonIdx = repoAndTag.lastIndexOf(':');
    if (colonIdx > 0) {
      final repo = repoAndTag.substring(0, colonIdx);
      final tag = repoAndTag.substring(colonIdx + 1);
      validateRepository(repo);
      validateTag(tag);
    } else {
      validateRepository(repoAndTag);
    }

    return ref;
  }

  /// Returns true if the image reference enforces OCI signature verification
  /// via `ostree-image-signed:`.
  static bool isSignedImageRef(String ref) {
    return ref.trim().startsWith('ostree-image-signed:');
  }

  /// Validates a Linux kernel boot argument for `rpm-ostree kargs`.
  static String validateKarg(String raw) {
    final arg = raw.trim();
    if (arg.isEmpty) {
      throw ArgumentError('Kernel argument cannot be empty');
    }
    if (arg.length > maxKargLength) {
      throw ArgumentError('Kernel argument is too long (max $maxKargLength chars)');
    }
    if (arg.startsWith('-')) {
      throw ArgumentError('Kernel argument cannot start with "-"');
    }
    if (_controlChars.hasMatch(arg) || _whitespace.hasMatch(arg)) {
      throw ArgumentError('Kernel argument cannot contain whitespace or control characters');
    }
    final eqIdx = arg.indexOf('=');
    final key = eqIdx >= 0 ? arg.substring(0, eqIdx) : arg;
    if (!_kargKeyRe.hasMatch(key)) {
      throw ArgumentError('Invalid kernel argument key: $key');
    }
    return arg;
  }

  /// Validates an OSTree commit hash for `rpm-ostree db diff`.
  static String validateCommitHash(String raw) {
    final commit = raw.trim();
    if (!_commitRe.hasMatch(commit)) {
      throw ArgumentError('Invalid OSTree commit hash: $commit');
    }
    return commit;
  }

  /// Validates a systemd timer unit name against the strict allowlist.
  static String validateTimerUnit(String raw) {
    final unit = raw.trim();
    if (!allowedTimerUnits.contains(unit)) {
      throw ArgumentError('Unsupported systemd unit: $unit');
    }
    return unit;
  }

  /// Validates a D-Bus peer-to-peer transaction address (must be a local Unix socket).
  static String validateDbusTransactionAddress(String address) {
    final trimmed = address.trim();
    if (!trimmed.startsWith('unix:') ||
        _controlChars.hasMatch(trimmed) ||
        trimmed.length > 512) {
      throw FormatException('Rejected unexpected D-Bus transaction address');
    }
    return trimmed;
  }

  /// Strips ANSI escape sequences and non-printable control chars, and redacts
  /// any Bearer tokens or Authorization headers before writing to the UI log.
  static String sanitizeLogLine(String raw) {
    var s = raw.replaceAll(_ansiEscapeRe, '');
    s = s.replaceAll(_bearerRe, r'$1[REDACTED]');
    s = s.replaceAll(_authHeaderRe, r'$1[REDACTED]');
    // Remove control chars except tab (0x09).
    s = s.replaceAll(RegExp(r'[\x00-\x08\x0A-\x1F\x7F]'), '');
    return s;
  }
}
