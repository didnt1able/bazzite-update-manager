import 'dart:async';

import 'package:dbus/dbus.dart';

import '../models/ostree_models.dart';
import 'input_validator.dart';

const String rpmOstreeServiceName = 'org.projectatomic.rpmostree1';
const String rpmOstreeSysrootPath = '/org/projectatomic/rpmostree1/Sysroot';
const String rpmOstreeSysrootInterface = 'org.projectatomic.rpmostree1.Sysroot';
const String rpmOstreeOsInterface = 'org.projectatomic.rpmostree1.OS';
const String rpmOstreeTransactionInterface =
    'org.projectatomic.rpmostree1.Transaction';
const String rpmOstreeDefaultOsPath = '/org/projectatomic/rpmostree1/default';

/// Output chunk emitted by a D-Bus transaction or CLI command.
class CommandOutputChunk {
  const CommandOutputChunk({
    this.line,
    this.isError = false,
    this.replaceLastLine = false,
    this.progressPercent,
    this.progressLabel,
    this.exitCode,
  });

  final String? line;
  final bool isError;
  final bool replaceLastLine;
  final double? progressPercent;
  final String? progressLabel;
  final int? exitCode;

  bool get isExit => exitCode != null;
}

/// Supported mutating operations routed over org.projectatomic.rpmostree1.OS.
enum RpmOstreeDbusMethod {
  upgrade,
  rollback,
  cleanup,
  pkgChange,
  refreshMd,
}

class RpmOstreeDbusAction {
  const RpmOstreeDbusAction({
    required this.method,
    this.cleanupElements = const [],
    this.packagesAdded = const [],
    this.packagesRemoved = const [],
  });

  final RpmOstreeDbusMethod method;
  final List<String> cleanupElements;
  final List<String> packagesAdded;
  final List<String> packagesRemoved;
}

/// Pure mappers between D-Bus GVariant values and [OstreeStatus] models.
/// Explicitly ignores "base-commit-meta" so the ~608 KB manifest blob is never
/// unpacked.
class RpmOstreeDbusMapper {
  /// Maps a [CommandSpec] to a D-Bus OS method when Fedora/Bazzite polkit
  /// supports it directly; returns null for CLI-only ops (pin, rebase, kargs,
  /// systemctl, uupd, etc.).
  static RpmOstreeDbusAction? resolveAction(CommandSpec spec) {
    if (TrustedBinaries.basename(spec.executable) != 'rpm-ostree' ||
        spec.args.isEmpty) {
      return null;
    }
    final sub = spec.args.first;
    switch (sub) {
      case 'upgrade':
        if (spec.args.length == 1) {
          return const RpmOstreeDbusAction(method: RpmOstreeDbusMethod.upgrade);
        }
        return null; // --check / --preview stay on CLI for rich diff output
      case 'refresh-md':
        return const RpmOstreeDbusAction(method: RpmOstreeDbusMethod.refreshMd);
      case 'rollback':
        return const RpmOstreeDbusAction(method: RpmOstreeDbusMethod.rollback);
      case 'cleanup':
        final elements = <String>[];
        for (final arg in spec.args.skip(1)) {
          switch (arg) {
            case '-p':
            case '--pending':
              elements.add('pending');
            case '-r':
            case '--rollback':
              elements.add('rollback');
            case '-m':
            case '--repomd':
              elements.add('repomd');
            case '-b':
            case '--base':
              elements.add('base');
          }
        }
        if (elements.isEmpty) return null;
        return RpmOstreeDbusAction(
          method: RpmOstreeDbusMethod.cleanup,
          cleanupElements: elements,
        );
      case 'install':
        final pkgs = spec.args
            .skip(1)
            .where((a) => a != '--' && !a.startsWith('-'))
            .toList();
        if (pkgs.isEmpty) return null;
        return RpmOstreeDbusAction(
          method: RpmOstreeDbusMethod.pkgChange,
          packagesAdded: pkgs,
        );
      case 'uninstall':
        final pkgs = spec.args
            .skip(1)
            .where((a) => a != '--' && !a.startsWith('-'))
            .toList();
        if (pkgs.isEmpty) return null;
        return RpmOstreeDbusAction(
          method: RpmOstreeDbusMethod.pkgChange,
          packagesRemoved: pkgs,
        );
      default:
        return null;
    }
  }

  static OstreeStatus statusFromDbus({
    required DBusValue deploymentsValue,
    DBusValue? activeTransactionValue,
    DBusValue? cachedUpdateValue,
  }) {
    final deps = <OstreeDeployment>[];
    if (deploymentsValue is DBusArray) {
      for (var i = 0; i < deploymentsValue.children.length; i++) {
        final item = deploymentsValue.children[i];
        final dict = _asStringVariantMap(item);
        if (dict != null) {
          deps.add(deploymentFromDbus(dict, index: i));
        }
      }
    }

    String? tx;
    if (activeTransactionValue is DBusStruct &&
        activeTransactionValue.children.isNotEmpty) {
      final first = activeTransactionValue.children.first;
      if (first is DBusString && first.value.isNotEmpty) {
        tx = first.value;
      }
    }

    Map<String, dynamic>? cachedUpdate;
    final cuDict = _asStringVariantMap(cachedUpdateValue);
    if (cuDict != null && cuDict.isNotEmpty) {
      cachedUpdate = <String, dynamic>{};
      for (final entry in cuDict.entries) {
        if (entry.key == 'base-commit-meta') continue;
        final v = _unwrapSimple(entry.value);
        if (v != null) cachedUpdate[entry.key] = v;
      }
    }

    return OstreeStatus(
      deployments: deps,
      transaction: tx,
      cachedUpdate: cachedUpdate,
    );
  }

  static OstreeDeployment deploymentFromDbus(
    Map<String, DBusValue> map, {
    required int index,
  }) {
    // Explicitly skip 'base-commit-meta' — never unpack it.
    final tsSeconds = _intVal(map['timestamp']);
    return OstreeDeployment(
      index: index,
      id: _strVal(map['id']),
      osname: _strVal(map['osname'], fallback: 'default'),
      checksum: _strVal(map['checksum']),
      version: _strVal(map['version'], fallback: 'unknown'),
      timestamp: DateTime.fromMillisecondsSinceEpoch(
        tsSeconds * 1000,
        isUtc: true,
      ),
      booted: _boolVal(map['booted']),
      staged: _boolVal(map['staged']),
      pinned: _boolVal(map['pinned']),
      unlocked: _strVal(map['unlocked'], fallback: 'none'),
      regenerateInitramfs: _boolVal(map['regenerate-initramfs']),
      serial: _intVal(map['serial']),
      containerImageReference: _strVal(
        map['container-image-reference'],
        fallback: _strVal(map['origin']),
      ),
      containerImageReferenceDigest:
          _strVal(map['container-image-reference-digest']),
      requestedPackages: _strListVal(map['requested-packages']),
      packages: _strListVal(map['packages']),
      requestedLocalPackages: _strListVal(map['requested-local-packages']),
      requestedBaseRemovals: _strListVal(map['requested-base-removals']),
      baseRemovals: _strListVal(map['base-removals']),
      requestedBaseLocalReplacements:
          _strListVal(map['requested-base-local-replacements']),
      baseLocalReplacements: _strListVal(map['base-local-replacements']),
      baseRemoteReplacements: _mapVal(map['base-remote-replacements']),
      requestedLocalFileoverridePackages:
          _strListVal(map['requested-local-fileoverride-packages']),
    );
  }

  static Map<String, DBusValue>? _asStringVariantMap(DBusValue? v) {
    if (v == null) return null;
    if (v is DBusVariant) return _asStringVariantMap(v.value);
    if (v is DBusDict) {
      final out = <String, DBusValue>{};
      for (final entry in v.children.entries) {
        if (entry.key is DBusString) {
          final key = (entry.key as DBusString).value;
          if (key == 'base-commit-meta') continue;
          final val = entry.value;
          out[key] = val is DBusVariant ? val.value : val;
        }
      }
      return out;
    }
    return null;
  }

  static String _strVal(DBusValue? v, {String fallback = ''}) {
    if (v is DBusVariant) return _strVal(v.value, fallback: fallback);
    if (v is DBusString) return v.value;
    return fallback;
  }

  static bool _boolVal(DBusValue? v) {
    if (v is DBusVariant) return _boolVal(v.value);
    if (v is DBusBoolean) return v.value;
    return false;
  }

  static int _intVal(DBusValue? v) {
    if (v is DBusVariant) return _intVal(v.value);
    if (v is DBusUint64) return v.value;
    if (v is DBusInt64) return v.value;
    if (v is DBusUint32) return v.value;
    if (v is DBusInt32) return v.value;
    return 0;
  }

  static List<String> _strListVal(DBusValue? v) {
    if (v is DBusVariant) return _strListVal(v.value);
    if (v is DBusArray) {
      return v.children.whereType<DBusString>().map((s) => s.value).toList();
    }
    return const [];
  }

  static Map<String, dynamic> _mapVal(DBusValue? v) {
    if (v is DBusVariant) return _mapVal(v.value);
    if (v is DBusDict) {
      final out = <String, dynamic>{};
      for (final entry in v.children.entries) {
        if (entry.key is DBusString) {
          out[(entry.key as DBusString).value] = _unwrapSimple(entry.value);
        }
      }
      return out;
    }
    return const {};
  }

  static dynamic _unwrapSimple(DBusValue v) {
    if (v is DBusVariant) return _unwrapSimple(v.value);
    if (v is DBusString) return v.value;
    if (v is DBusBoolean) return v.value;
    if (v is DBusUint64) return v.value;
    if (v is DBusInt64) return v.value;
    if (v is DBusUint32) return v.value;
    if (v is DBusInt32) return v.value;
    if (v is DBusArray) {
      return v.children.map(_unwrapSimple).toList();
    }
    return null;
  }
}

/// Live client for org.projectatomic.rpmostree1 over the system D-Bus.
class RpmOstreeDbusClient {
  /// Returns true when a D-Bus error represents an explicit authorization
  /// denial/cancellation or a busy daemon (where falling back to CLI pkexec
  /// would be wrong or redundant).
  static bool isNonFallbackError(Object error) {
    final msg = error.toString().toLowerCase();
    return msg.contains('notauthorized') ||
        msg.contains('not authorized') ||
        msg.contains('authorization') && msg.contains('cancel') ||
        msg.contains('dismissed') ||
        msg.contains('transaction in progress') ||
        msg.contains('already running');
  }

  RpmOstreeDbusClient({DBusClient? systemClient})
      : _providedClient = systemClient;

  final DBusClient? _providedClient;
  DBusClient? _client;
  DBusRemoteObject? _sysroot;
  DBusRemoteObject? _osObject;
  String _osPath = rpmOstreeDefaultOsPath;
  bool _registeredClient = false;
  bool _available = false;
  bool _signalsSubscribed = false;

  final StreamController<void> _statusChangeController =
      StreamController<void>.broadcast();
  StreamSubscription<DBusPropertiesChangedSignal>? _sysrootPropSub;
  StreamSubscription<DBusPropertiesChangedSignal>? _osPropSub;

  DBusClient? _activePeerClient;

  bool get isAvailable => _available;
  bool get hasSignalSubscription => _signalsSubscribed;
  Stream<void> get onStatusChanged => _statusChangeController.stream;

  Future<void> _ensureConnected() async {
    if (_client != null && _sysroot != null) return;
    final client = _providedClient ?? DBusClient.system();
    final sysroot = DBusRemoteObject(
      client,
      name: rpmOstreeServiceName,
      path: DBusObjectPath(rpmOstreeSysrootPath),
    );
    // Probe Booted property (read-only) to verify rpm-ostreed is reachable.
    final bootedVal = await sysroot
        .getProperty(rpmOstreeSysrootInterface, 'Booted')
        .timeout(const Duration(seconds: 5));
    if (bootedVal is DBusObjectPath && bootedVal.value.isNotEmpty) {
      _osPath = bootedVal.value;
    }
    _client = client;
    _sysroot = sysroot;
    _osObject = DBusRemoteObject(
      client,
      name: rpmOstreeServiceName,
      path: DBusObjectPath(_osPath),
    );
    _available = true;
    _attachSignals();
  }

  void _attachSignals() {
    if (_signalsSubscribed) return;
    try {
      _sysrootPropSub = _sysroot?.propertiesChanged.listen(
        (sig) {
          if (sig.propertiesInterface == rpmOstreeSysrootInterface) {
            final booted = sig.changedProperties['Booted'];
            if (booted is DBusObjectPath &&
                booted.value.isNotEmpty &&
                booted.value != _osPath) {
              _osPath = booted.value;
              _rebindOsObject();
            }
            if (!_statusChangeController.isClosed) {
              _statusChangeController.add(null);
            }
          }
        },
        onError: (_) {},
      );
      _osPropSub = _osObject?.propertiesChanged.listen(
        (sig) {
          if (sig.propertiesInterface == rpmOstreeOsInterface &&
              !_statusChangeController.isClosed) {
            _statusChangeController.add(null);
          }
        },
        onError: (_) {},
      );
      _signalsSubscribed = true;
    } catch (_) {
      _signalsSubscribed = false;
    }
  }

  void _rebindOsObject() {
    _osPropSub?.cancel();
    if (_client == null) return;
    _osObject = DBusRemoteObject(
      _client!,
      name: rpmOstreeServiceName,
      path: DBusObjectPath(_osPath),
    );
    _osPropSub = _osObject?.propertiesChanged.listen(
      (sig) {
        if (sig.propertiesInterface == rpmOstreeOsInterface &&
            !_statusChangeController.isClosed) {
          _statusChangeController.add(null);
        }
      },
      onError: (_) {},
    );
  }

  /// Read-only status fetch from Sysroot + OS properties. Never mutates state.
  Future<OstreeStatus> fetchStatus() async {
    await _ensureConnected();
    final sysroot = _sysroot!;
    final osObj = _osObject!;

    final deploymentsVal = await sysroot
        .getProperty(rpmOstreeSysrootInterface, 'Deployments')
        .timeout(const Duration(seconds: 10));

    DBusValue? activeTxVal;
    try {
      activeTxVal = await sysroot
          .getProperty(rpmOstreeSysrootInterface, 'ActiveTransaction')
          .timeout(const Duration(seconds: 5));
    } catch (_) {}

    DBusValue? cachedUpdateVal;
    try {
      cachedUpdateVal = await osObj
          .getProperty(rpmOstreeOsInterface, 'CachedUpdate')
          .timeout(const Duration(seconds: 5));
    } catch (_) {}

    return RpmOstreeDbusMapper.statusFromDbus(
      deploymentsValue: deploymentsVal,
      activeTransactionValue: activeTxVal,
      cachedUpdateValue: cachedUpdateVal,
    );
  }

  Future<void> _registerClientBestEffort() async {
    if (_registeredClient || _sysroot == null) return;
    try {
      await _sysroot!.callMethod(
        rpmOstreeSysrootInterface,
        'RegisterClient',
        [
          DBusDict.stringVariant({
            'id': const DBusString('bazzite-update-manager'),
          }),
        ],
      ).timeout(const Duration(seconds: 5));
      _registeredClient = true;
    } catch (_) {
      // Non-fatal; some older daemons or policies may not require registration.
    }
  }

  /// Starts a mutating transaction on org.projectatomic.rpmostree1.OS and
  /// returns the peer-to-peer transaction address. Throws if the method call
  /// fails BEFORE a transaction starts (allowing the caller to fall back to CLI).
  Future<String> startTransactionAddress(RpmOstreeDbusAction action) async {
    await _ensureConnected();
    await _registerClientBestEffort();
    final osObj = _osObject!;

    final options = DBusDict.stringVariant(const {});
    late final DBusMethodSuccessResponse resp;

    switch (action.method) {
      case RpmOstreeDbusMethod.upgrade:
        resp = await osObj.callMethod(
          rpmOstreeOsInterface,
          'Upgrade',
          [options],
          replySignature: DBusSignature('s'),
          allowInteractiveAuthorization: true,
        );
      case RpmOstreeDbusMethod.rollback:
        resp = await osObj.callMethod(
          rpmOstreeOsInterface,
          'Rollback',
          [options],
          replySignature: DBusSignature('s'),
          allowInteractiveAuthorization: true,
        );
      case RpmOstreeDbusMethod.refreshMd:
        resp = await osObj.callMethod(
          rpmOstreeOsInterface,
          'RefreshMd',
          [options],
          replySignature: DBusSignature('s'),
          allowInteractiveAuthorization: true,
        );
      case RpmOstreeDbusMethod.cleanup:
        resp = await osObj.callMethod(
          rpmOstreeOsInterface,
          'Cleanup',
          [DBusArray.string(action.cleanupElements)],
          replySignature: DBusSignature('s'),
          allowInteractiveAuthorization: true,
        );
      case RpmOstreeDbusMethod.pkgChange:
        resp = await osObj.callMethod(
          rpmOstreeOsInterface,
          'PkgChange',
          [
            options,
            DBusArray.string(action.packagesAdded),
            DBusArray.string(action.packagesRemoved),
          ],
          replySignature: DBusSignature('s'),
          allowInteractiveAuthorization: true,
        );
    }

    if (resp.returnValues.isEmpty || resp.returnValues.first is! DBusString) {
      throw StateError('rpm-ostreed did not return a transaction address');
    }
    return InputValidator.validateDbusTransactionAddress(
      (resp.returnValues.first as DBusString).value,
    );
  }

  /// Connects to the peer-to-peer transaction address, streams progress and
  /// messages, and finishes when the Finished signal arrives.
  Stream<CommandOutputChunk> streamTransaction(String txAddress) {
    final controller = StreamController<CommandOutputChunk>();

    () async {
      DBusClient? peer;
      StreamSubscription<DBusSignal>? sigSub;
      final finished = Completer<({bool success, String error})>();

      try {
        final validAddress =
            InputValidator.validateDbusTransactionAddress(txAddress);
        peer = DBusClient(DBusAddress(validAddress), messageBus: false);
        _activePeerClient = peer;

        final signals = DBusSignalStream(
          peer,
          path: DBusObjectPath('/'),
          interface: rpmOstreeTransactionInterface,
        );

        String? currentTask;
        sigSub = signals.listen(
          (sig) {
            switch (sig.name) {
              case 'Message':
                if (sig.values.isNotEmpty && sig.values[0] is DBusString) {
                  controller.add(
                    CommandOutputChunk(
                      line: (sig.values[0] as DBusString).value,
                    ),
                  );
                }
              case 'TaskBegin':
                if (sig.values.isNotEmpty && sig.values[0] is DBusString) {
                  currentTask = (sig.values[0] as DBusString).value;
                  controller.add(
                    CommandOutputChunk(
                      line: currentTask,
                      progressLabel: currentTask,
                    ),
                  );
                }
              case 'TaskEnd':
                if (sig.values.isNotEmpty && sig.values[0] is DBusString) {
                  final text = (sig.values[0] as DBusString).value;
                  controller.add(
                    CommandOutputChunk(
                      line: text.isNotEmpty ? text : 'Done',
                      progressPercent: 100,
                      progressLabel: currentTask,
                    ),
                  );
                }
              case 'PercentProgress':
                if (sig.values.length >= 2) {
                  final text = sig.values[0] is DBusString
                      ? (sig.values[0] as DBusString).value
                      : (currentTask ?? '');
                  final pct = sig.values[1] is DBusUint32
                      ? (sig.values[1] as DBusUint32).value.toDouble()
                      : 0.0;
                  controller.add(
                    CommandOutputChunk(
                      line: '$text: ${pct.round()}%',
                      replaceLastLine: true,
                      progressPercent: pct.clamp(0.0, 100.0),
                      progressLabel: text.isNotEmpty ? text : currentTask,
                    ),
                  );
                }
              case 'DownloadProgress':
                final formatted = _formatDownloadProgress(sig.values);
                if (formatted != null) {
                  controller.add(
                    CommandOutputChunk(
                      line: formatted.text,
                      replaceLastLine: true,
                      progressPercent: formatted.percent,
                      progressLabel: currentTask ?? 'Downloading',
                    ),
                  );
                }
              case 'Finished':
                final ok = sig.values.isNotEmpty &&
                    sig.values[0] is DBusBoolean &&
                    (sig.values[0] as DBusBoolean).value;
                final err = sig.values.length >= 2 && sig.values[1] is DBusString
                    ? (sig.values[1] as DBusString).value
                    : '';
                if (!finished.isCompleted) {
                  finished.complete((success: ok, error: err));
                }
            }
          },
          onError: (Object e) {
            if (!finished.isCompleted) {
              finished.complete((success: false, error: e.toString()));
            }
          },
          onDone: () {
            if (!finished.isCompleted) {
              finished.complete((
                success: false,
                error: 'Transaction socket closed unexpectedly',
              ));
            }
          },
        );

        await peer.callMethod(
          path: DBusObjectPath('/'),
          interface: rpmOstreeTransactionInterface,
          name: 'Start',
          values: const [],
        );

        final result = await finished.future;
        if (!result.success && result.error.isNotEmpty) {
          controller.add(
            CommandOutputChunk(line: result.error, isError: true),
          );
        }
        controller.add(CommandOutputChunk(exitCode: result.success ? 0 : 1));
      } catch (e) {
        controller.add(
          CommandOutputChunk(line: 'D-Bus transaction error: $e', isError: true),
        );
        controller.add(const CommandOutputChunk(exitCode: 1));
      } finally {
        await sigSub?.cancel();
        if (_activePeerClient == peer) {
          _activePeerClient = null;
        }
        await peer?.close();
        await controller.close();
      }
    }();

    return controller.stream;
  }

  static ({String text, double? percent})? _formatDownloadProgress(
    List<DBusValue> values,
  ) {
    // DownloadProgress signature: (tt)(uu)(uuu)(uuut)(uu)(tt)
    // content = values[4] -> (fetched, requested)
    // transfer = values[5] -> (bytes_transferred, bytes_per_second)
    try {
      double? pct;
      String detail = 'Downloading...';
      if (values.length >= 5 && values[4] is DBusStruct) {
        final c = (values[4] as DBusStruct).children;
        if (c.length >= 2 && c[0] is DBusUint32 && c[1] is DBusUint32) {
          final fetched = (c[0] as DBusUint32).value;
          final requested = (c[1] as DBusUint32).value;
          if (requested > 0) {
            pct = (fetched * 100.0 / requested).clamp(0.0, 100.0);
            detail = 'Receiving objects: $fetched/$requested (${pct.round()}%)';
          }
        }
      }
      if (values.length >= 6 && values[5] is DBusStruct) {
        final t = (values[5] as DBusStruct).children;
        if (t.length >= 2 && t[0] is DBusUint64 && t[1] is DBusUint64) {
          final mb = (t[0] as DBusUint64).value / (1024 * 1024);
          final speed = (t[1] as DBusUint64).value / (1024 * 1024);
          detail =
              '$detail — ${mb.toStringAsFixed(1)} MB (${speed.toStringAsFixed(1)} MB/s)';
        }
      }
      return (text: detail, percent: pct);
    } catch (_) {
      return null;
    }
  }

  Future<void> cancelActiveTransaction() async {
    final peer = _activePeerClient;
    if (peer == null) return;
    try {
      await peer.callMethod(
        path: DBusObjectPath('/'),
        interface: rpmOstreeTransactionInterface,
        name: 'Cancel',
        values: const [],
      ).timeout(const Duration(seconds: 5));
    } catch (_) {}
  }

  Future<void> dispose() async {
    await _sysrootPropSub?.cancel();
    await _osPropSub?.cancel();
    if (_registeredClient && _sysroot != null) {
      try {
        await _sysroot!.callMethod(
          rpmOstreeSysrootInterface,
          'UnregisterClient',
          [DBusDict.stringVariant(const {})],
        ).timeout(const Duration(seconds: 2));
      } catch (_) {}
      _registeredClient = false;
    }
    await _activePeerClient?.close();
    _activePeerClient = null;
    if (_providedClient == null) {
      await _client?.close();
    }
    _client = null;
    _sysroot = null;
    _osObject = null;
    await _statusChangeController.close();
  }
}
