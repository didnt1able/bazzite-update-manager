import 'dart:convert';

import '../backend/input_validator.dart';

class OstreeStatus {
  const OstreeStatus({
    required this.deployments,
    this.transaction,
    this.cachedUpdate,
    this.updateDriver,
  });

  final List<OstreeDeployment> deployments;
  final String? transaction;
  final Map<String, dynamic>? cachedUpdate;
  final Map<String, dynamic>? updateDriver;

  String get daemonState =>
      (transaction == null || transaction!.isEmpty) ? 'idle' : transaction!;

  bool get isBusy => transaction != null && transaction!.isNotEmpty;

  OstreeDeployment? get bootedDeployment {
    for (final d in deployments) {
      if (d.booted) return d;
    }
    return null;
  }

  OstreeDeployment? get stagedDeployment {
    for (final d in deployments) {
      if (d.staged) return d;
    }
    return null;
  }

  List<OstreeDeployment> get rollbackDeployments =>
      deployments.where((d) => !d.booted && !d.staged).toList();

  /// Whether rpm-ostreed has a cached update ready that differs from the
  /// currently booted deployment.
  bool get hasCachedUpdate {
    final cu = cachedUpdate;
    if (cu == null || cu.isEmpty) return false;
    final ver = cachedUpdateVersion;
    final checksum = cachedUpdateChecksum;
    if ((ver == null || ver.isEmpty) && (checksum == null || checksum.isEmpty)) {
      return false;
    }
    final booted = bootedDeployment;
    if (booted != null &&
        checksum != null &&
        checksum.isNotEmpty &&
        checksum == booted.checksum) {
      return false;
    }
    return true;
  }

  String? get cachedUpdateVersion => cachedUpdate?['version'] as String?;

  String? get cachedUpdateChecksum => cachedUpdate?['checksum'] as String?;

  DateTime? get cachedUpdateTimestamp {
    final raw = cachedUpdate?['timestamp'];
    if (raw is num && raw.toInt() > 0) {
      return DateTime.fromMillisecondsSinceEpoch(
        raw.toInt() * 1000,
        isUtc: true,
      );
    }
    return null;
  }

  /// Cheap structural signature used to skip redundant UI notifications when
  /// a poll or PropertiesChanged signal returns an unchanged status.
  String get signature {
    final buf = StringBuffer();
    buf.write(transaction ?? '');
    buf.write('|');
    buf.write(cachedUpdateVersion ?? '');
    buf.write(':');
    buf.write(cachedUpdateChecksum ?? '');
    for (final d in deployments) {
      buf
        ..write('|')
        ..write(d.id)
        ..write(':')
        ..write(d.checksum)
        ..write(':')
        ..write(d.booted ? 'B' : '')
        ..write(d.staged ? 'S' : '')
        ..write(d.pinned ? 'P' : '')
        ..write(':')
        ..write(d.requestedPackages.length)
        ..write(':')
        ..write(d.requestedBaseRemovals.length);
    }
    return buf.toString();
  }

  /// Strips the massive "base-commit-meta" JSON member (~99.5% of typical
  /// rpm-ostree status --json output) before decoding, without parsing it.
  static String stripBaseCommitMeta(String rawJson) {
    const targetKey = '"base-commit-meta"';
    if (!rawJson.contains(targetKey)) return rawJson;

    final out = StringBuffer();
    final n = rawJson.length;
    var i = 0;
    var lastCopy = 0;

    while (i < n) {
      final ch = rawJson.codeUnitAt(i);
      if (ch == 0x22 /* " */) {
        final strStart = i;
        final strEnd = _scanJsonStringEnd(rawJson, i);
        if (strEnd - strStart == targetKey.length &&
            rawJson.startsWith(targetKey, strStart)) {
          var j = strEnd;
          while (j < n && _isWhitespace(rawJson.codeUnitAt(j))) {
            j++;
          }
          if (j < n && rawJson.codeUnitAt(j) == 0x3A /* : */) {
            j++;
            while (j < n && _isWhitespace(rawJson.codeUnitAt(j))) {
              j++;
            }
            final valEnd = _scanJsonValueEnd(rawJson, j);
            out.write(rawJson.substring(lastCopy, strStart));
            out.write('"base-commit-meta":null');
            lastCopy = valEnd;
            i = valEnd;
            continue;
          }
        }
        i = strEnd;
        continue;
      }
      i++;
    }

    if (lastCopy < n) {
      out.write(rawJson.substring(lastCopy));
    }
    return out.toString();
  }

  static bool _isWhitespace(int c) =>
      c == 0x20 || c == 0x09 || c == 0x0A || c == 0x0D;

  static int _scanJsonStringEnd(String s, int start) {
    final n = s.length;
    var i = start + 1;
    while (i < n) {
      final c = s.codeUnitAt(i);
      if (c == 0x5C /* backslash */) {
        i += 2;
        continue;
      }
      if (c == 0x22 /* " */) {
        return i + 1;
      }
      i++;
    }
    return n;
  }

  static int _scanJsonValueEnd(String s, int start) {
    final n = s.length;
    if (start >= n) return n;
    final first = s.codeUnitAt(start);
    if (first == 0x22 /* " */) {
      return _scanJsonStringEnd(s, start);
    }
    if (first == 0x7B /* { */ || first == 0x5B /* [ */) {
      var depth = 0;
      var i = start;
      while (i < n) {
        final c = s.codeUnitAt(i);
        if (c == 0x22 /* " */) {
          i = _scanJsonStringEnd(s, i);
          continue;
        }
        if (c == 0x7B /* { */ || c == 0x5B /* [ */) {
          depth++;
        } else if (c == 0x7D /* } */ || c == 0x5D /* ] */) {
          depth--;
          if (depth == 0) return i + 1;
        }
        i++;
      }
      return n;
    }
    var i = start;
    while (i < n) {
      final c = s.codeUnitAt(i);
      if (c == 0x2C /* , */ ||
          c == 0x7D /* } */ ||
          c == 0x5D /* ] */ ||
          _isWhitespace(c)) {
        break;
      }
      i++;
    }
    return i;
  }

  factory OstreeStatus.fromJsonString(String rawJson) {
    final stripped = stripBaseCommitMeta(rawJson);
    final decoded = jsonDecode(stripped) as Map<String, dynamic>;
    return OstreeStatus.fromJson(decoded);
  }

  factory OstreeStatus.fromJson(Map<String, dynamic> json) {
    final rawDeps = (json['deployments'] as List<dynamic>? ?? const []);
    final deps = <OstreeDeployment>[];
    for (var i = 0; i < rawDeps.length; i++) {
      deps.add(
        OstreeDeployment.fromJson(rawDeps[i] as Map<String, dynamic>, index: i),
      );
    }

    String? tx;
    final rawTx = json['transaction'];
    if (rawTx is String) {
      tx = rawTx;
    } else if (rawTx is List && rawTx.isNotEmpty) {
      tx = rawTx.first.toString();
    }

    return OstreeStatus(
      deployments: deps,
      transaction: tx,
      cachedUpdate: json['cached-update'] is Map<String, dynamic>
          ? json['cached-update'] as Map<String, dynamic>
          : null,
      updateDriver: json['update-driver'] is Map<String, dynamic>
          ? json['update-driver'] as Map<String, dynamic>
          : null,
    );
  }

  OstreeStatus copyWithDeployments(List<OstreeDeployment> newDeployments) {
    return OstreeStatus(
      deployments: newDeployments,
      transaction: transaction,
      cachedUpdate: cachedUpdate,
      updateDriver: updateDriver,
    );
  }
}

class OstreeDeployment {
  const OstreeDeployment({
    required this.index,
    required this.id,
    required this.osname,
    required this.checksum,
    required this.version,
    required this.timestamp,
    required this.booted,
    required this.staged,
    required this.pinned,
    required this.unlocked,
    required this.regenerateInitramfs,
    required this.serial,
    required this.containerImageReference,
    required this.containerImageReferenceDigest,
    required this.requestedPackages,
    required this.packages,
    required this.requestedLocalPackages,
    required this.requestedBaseRemovals,
    required this.baseRemovals,
    required this.requestedBaseLocalReplacements,
    required this.baseLocalReplacements,
    required this.baseRemoteReplacements,
    required this.requestedLocalFileoverridePackages,
  });

  final int index;
  final String id;
  final String osname;
  final String checksum;
  final String version;
  final DateTime timestamp;
  final bool booted;
  final bool staged;
  final bool pinned;
  final String unlocked;
  final bool regenerateInitramfs;
  final int serial;
  final String containerImageReference;
  final String containerImageReferenceDigest;
  final List<String> requestedPackages;
  final List<String> packages;
  final List<String> requestedLocalPackages;
  final List<String> requestedBaseRemovals;
  final List<String> baseRemovals;
  final List<String> requestedBaseLocalReplacements;
  final List<String> baseLocalReplacements;
  final Map<String, dynamic> baseRemoteReplacements;
  final List<String> requestedLocalFileoverridePackages;

  static const List<String> _knownPrefixes = [
    'ostree-image-signed:docker://',
    'ostree-image-signed:registry:',
    'ostree-unverified-image:docker://',
    'ostree-unverified-image:registry:',
    'ostree-unverified-registry:',
    'docker://',
  ];

  /// E.g. "ostree-image-signed:docker://" or "ostree-unverified-registry:"
  String get transport {
    for (final prefix in _knownPrefixes) {
      if (containerImageReference.startsWith(prefix)) {
        return prefix;
      }
    }
    if (containerImageReference.startsWith('ostree-remote-image:') ||
        containerImageReference.startsWith('ostree-remote-registry:')) {
      final dockerIdx = containerImageReference.indexOf(':docker://');
      if (dockerIdx != -1) {
        return containerImageReference.substring(
          0,
          dockerIdx + ':docker://'.length,
        );
      }
      final regIdx = containerImageReference.indexOf(':registry:');
      if (regIdx != -1) {
        return containerImageReference.substring(
          0,
          regIdx + ':registry:'.length,
        );
      }
    }
    final idx = containerImageReference.indexOf('://');
    if (idx == -1) return 'ostree-image-signed:docker://';
    return containerImageReference.substring(0, idx + 3);
  }

  /// Everything after the ostree-rs-ext transport prefix, e.g.
  /// "ghcr.io/ublue-os/bazzite-nvidia:unstable"
  String get imageWithoutTransport {
    for (final prefix in _knownPrefixes) {
      if (containerImageReference.startsWith(prefix)) {
        return containerImageReference.substring(prefix.length);
      }
    }
    if (containerImageReference.startsWith('ostree-remote-image:') ||
        containerImageReference.startsWith('ostree-remote-registry:')) {
      final dockerIdx = containerImageReference.indexOf(':docker://');
      if (dockerIdx != -1) {
        return containerImageReference.substring(
          dockerIdx + ':docker://'.length,
        );
      }
      final regIdx = containerImageReference.indexOf(':registry:');
      if (regIdx != -1) {
        return containerImageReference.substring(regIdx + ':registry:'.length);
      }
    }
    final idx = containerImageReference.indexOf('://');
    if (idx == -1) return containerImageReference;
    return containerImageReference.substring(idx + 3);
  }

  String get _imageWithoutDigest {
    final noTransport = imageWithoutTransport;
    final atIdx = noTransport.indexOf('@');
    return atIdx == -1 ? noTransport : noTransport.substring(0, atIdx);
  }

  /// E.g. "ghcr.io"
  String get registry {
    final noDigest = _imageWithoutDigest;
    final slash = noDigest.indexOf('/');
    if (slash == -1) return 'ghcr.io';
    return noDigest.substring(0, slash);
  }

  /// E.g. "ublue-os/bazzite-nvidia"
  String get repository {
    final noDigest = _imageWithoutDigest;
    final slash = noDigest.indexOf('/');
    if (slash == -1) return noDigest;
    final rest = noDigest.substring(slash + 1);
    final colon = rest.lastIndexOf(':');
    if (colon == -1) return rest;
    return rest.substring(0, colon);
  }

  /// E.g. "bazzite-nvidia"
  String get imageName {
    final repo = repository;
    final slash = repo.lastIndexOf('/');
    return slash == -1 ? repo : repo.substring(slash + 1);
  }

  /// E.g. "unstable" or "stable"
  String get tag {
    final noDigest = _imageWithoutDigest;
    final slash = noDigest.lastIndexOf('/');
    final colon = noDigest.lastIndexOf(':');
    if (colon == -1 || colon < slash) return 'latest';
    return noDigest.substring(colon + 1);
  }

  String get shortDigest {
    if (containerImageReferenceDigest.isEmpty) return '';
    final clean = containerImageReferenceDigest.replaceFirst('sha256:', '');
    return clean.length > 12 ? clean.substring(0, 12) : clean;
  }

  String get shortChecksum =>
      checksum.length > 12 ? checksum.substring(0, 12) : checksum;

  List<String> get layeredPackages =>
      requestedPackages.isNotEmpty ? requestedPackages : packages;

  List<String> get removedPackages =>
      requestedBaseRemovals.isNotEmpty ? requestedBaseRemovals : baseRemovals;

  List<String> get overriddenPackages => {
        ...requestedBaseLocalReplacements,
        ...baseLocalReplacements,
        ...baseRemoteReplacements.keys,
        ...requestedLocalFileoverridePackages,
      }.toList();

  bool get hasModifications =>
      layeredPackages.isNotEmpty ||
      removedPackages.isNotEmpty ||
      overriddenPackages.isNotEmpty ||
      requestedLocalPackages.isNotEmpty;

  factory OstreeDeployment.fromJson(
    Map<String, dynamic> json, {
    required int index,
  }) {
    final tsSeconds = (json['timestamp'] as num?)?.toInt() ?? 0;
    return OstreeDeployment(
      index: index,
      id: (json['id'] as String?) ?? '',
      osname: (json['osname'] as String?) ?? 'default',
      checksum: (json['checksum'] as String?) ?? '',
      version: (json['version'] as String?) ?? 'unknown',
      timestamp: DateTime.fromMillisecondsSinceEpoch(
        tsSeconds * 1000,
        isUtc: true,
      ),
      booted: (json['booted'] as bool?) ?? false,
      staged: (json['staged'] as bool?) ?? false,
      pinned: (json['pinned'] as bool?) ?? false,
      unlocked: (json['unlocked'] as String?) ?? 'none',
      regenerateInitramfs: (json['regenerate-initramfs'] as bool?) ?? false,
      serial: (json['serial'] as num?)?.toInt() ?? 0,
      containerImageReference:
          (json['container-image-reference'] as String?) ??
              (json['origin'] as String?) ??
              '',
      containerImageReferenceDigest:
          (json['container-image-reference-digest'] as String?) ?? '',
      requestedPackages: _stringList(json['requested-packages']),
      packages: _stringList(json['packages']),
      requestedLocalPackages: _stringList(json['requested-local-packages']),
      requestedBaseRemovals: _stringList(json['requested-base-removals']),
      baseRemovals: _stringList(json['base-removals']),
      requestedBaseLocalReplacements:
          _stringList(json['requested-base-local-replacements']),
      baseLocalReplacements: _stringList(json['base-local-replacements']),
      baseRemoteReplacements: json['base-remote-replacements']
              is Map<String, dynamic>
          ? json['base-remote-replacements'] as Map<String, dynamic>
          : const {},
      requestedLocalFileoverridePackages:
          _stringList(json['requested-local-fileoverride-packages']),
    );
  }

  OstreeDeployment copyWith({
    bool? pinned,
    List<String>? requestedPackages,
    List<String>? requestedBaseRemovals,
  }) {
    return OstreeDeployment(
      index: index,
      id: id,
      osname: osname,
      checksum: checksum,
      version: version,
      timestamp: timestamp,
      booted: booted,
      staged: staged,
      pinned: pinned ?? this.pinned,
      unlocked: unlocked,
      regenerateInitramfs: regenerateInitramfs,
      serial: serial,
      containerImageReference: containerImageReference,
      containerImageReferenceDigest: containerImageReferenceDigest,
      requestedPackages: requestedPackages ?? this.requestedPackages,
      packages: packages,
      requestedLocalPackages: requestedLocalPackages,
      requestedBaseRemovals:
          requestedBaseRemovals ?? this.requestedBaseRemovals,
      baseRemovals: baseRemovals,
      requestedBaseLocalReplacements: requestedBaseLocalReplacements,
      baseLocalReplacements: baseLocalReplacements,
      baseRemoteReplacements: baseRemoteReplacements,
      requestedLocalFileoverridePackages: requestedLocalFileoverridePackages,
    );
  }

  static List<String> _stringList(dynamic value) {
    if (value is! List) return const [];
    return value.map((e) => e.toString()).toList();
  }
}

enum PackageChangeType { upgraded, added, removed, downgraded }

class PackageDiffEntry {
  const PackageDiffEntry({
    required this.name,
    required this.changeType,
    this.oldVersion,
    this.newVersion,
  });

  final String name;
  final PackageChangeType changeType;
  final String? oldVersion;
  final String? newVersion;
}

class GhcrTag {
  const GhcrTag({
    required this.tag,
    required this.channel,
    required this.isChannelAlias,
    this.fedoraVersion,
    this.dateStamp,
    this.buildNumber,
  });

  final String tag;
  final String channel; // stable, testing, unstable, other
  final bool isChannelAlias;
  final int? fedoraVersion;
  final String? dateStamp; // YYYYMMDD
  final int? buildNumber;

  String get formattedDate {
    if (dateStamp == null || dateStamp!.length != 8) return '';
    return '${dateStamp!.substring(0, 4)}-${dateStamp!.substring(4, 6)}-${dateStamp!.substring(6, 8)}';
  }

  static final _datedRegex = RegExp(
    r'^(?:(stable|testing|unstable)-)?(\d{2})\.(\d{8})(?:\.(\d+))?$',
  );
  static final _channelMajorRegex =
      RegExp(r'^(stable|testing|unstable)(?:-(\d{2}))?$');

  factory GhcrTag.parse(String tag) {
    if (tag == 'latest') {
      return GhcrTag(tag: tag, channel: 'stable', isChannelAlias: true);
    }
    final cm = _channelMajorRegex.firstMatch(tag);
    if (cm != null) {
      return GhcrTag(
        tag: tag,
        channel: cm.group(1)!,
        isChannelAlias: true,
        fedoraVersion: cm.group(2) != null ? int.tryParse(cm.group(2)!) : null,
      );
    }
    final dm = _datedRegex.firstMatch(tag);
    if (dm != null) {
      return GhcrTag(
        tag: tag,
        channel: dm.group(1) ?? 'stable',
        isChannelAlias: false,
        fedoraVersion: int.tryParse(dm.group(2)!),
        dateStamp: dm.group(3),
        buildNumber: dm.group(4) != null ? int.tryParse(dm.group(4)!) : 0,
      );
    }
    return GhcrTag(tag: tag, channel: 'other', isChannelAlias: false);
  }

  static int compareNewestFirst(GhcrTag a, GhcrTag b) {
    if (a.isChannelAlias != b.isChannelAlias) {
      return a.isChannelAlias ? -1 : 1;
    }
    if (a.isChannelAlias && b.isChannelAlias) {
      const order = {'stable': 0, 'testing': 1, 'unstable': 2, 'other': 3};
      final oa = order[a.channel] ?? 9;
      final ob = order[b.channel] ?? 9;
      if (oa != ob) return oa.compareTo(ob);
      return a.tag.compareTo(b.tag);
    }
    final da = a.dateStamp ?? '';
    final db = b.dateStamp ?? '';
    final dateCmp = db.compareTo(da);
    if (dateCmp != 0) return dateCmp;
    final ba = a.buildNumber ?? 0;
    final bb = b.buildNumber ?? 0;
    if (ba != bb) return bb.compareTo(ba);
    return a.tag.compareTo(b.tag);
  }
}

class AutoUpdateTimer {
  const AutoUpdateTimer({
    required this.unitName,
    required this.displayName,
    required this.description,
    required this.exists,
    required this.enabled,
    required this.active,
    this.nextRun,
  });

  final String unitName;
  final String displayName;
  final String description;
  final bool exists;
  final bool enabled;
  final bool active;
  final String? nextRun;

  AutoUpdateTimer copyWith({bool? enabled, bool? active, String? nextRun}) {
    return AutoUpdateTimer(
      unitName: unitName,
      displayName: displayName,
      description: description,
      exists: exists,
      enabled: enabled ?? this.enabled,
      active: active ?? this.active,
      nextRun: nextRun ?? this.nextRun,
    );
  }
}

class UupdStatus {
  const UupdStatus({
    required this.available,
    required this.canRunPasswordless,
    this.lastRunSummary,
    this.recentLogs = const [],
  });

  final bool available;
  final bool canRunPasswordless;
  final String? lastRunSummary;
  final List<String> recentLogs;
}

class OperationProgress {
  const OperationProgress({
    this.percent,
    this.label,
  });

  /// 0.0 to 100.0, or null for indeterminate.
  final double? percent;
  final String? label;
}

class CommandSpec {
  const CommandSpec({
    required this.executable,
    required this.args,
    required this.privileged,
    required this.description,
    this.stagesDeployment = false,
  });

  final String executable;
  final List<String> args;
  final bool privileged;
  final String description;
  final bool stagesDeployment;

  String get resolvedExecutable => TrustedBinaries.resolve(executable);

  String get effectiveExecutable =>
      privileged ? TrustedBinaries.pkexec : resolvedExecutable;

  List<String> get effectiveArgs => privileged
      ? [resolvedExecutable, ...args]
      : List<String>.unmodifiable(args);

  String get displayCommand =>
      [effectiveExecutable, ...effectiveArgs].join(' ');
}

enum LogStream { command, stdout, stderr, info, success, error }

class LogEntry {
  const LogEntry({
    required this.timestamp,
    required this.stream,
    required this.text,
  });

  final DateTime timestamp;
  final LogStream stream;
  final String text;
}
