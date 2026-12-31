import 'package:bazzite_ostree_manager/backend/commands.dart';
import 'package:bazzite_ostree_manager/backend/ghcr_service.dart';
import 'package:bazzite_ostree_manager/backend/input_validator.dart';
import 'package:bazzite_ostree_manager/backend/rpm_ostree_dbus.dart';
import 'package:bazzite_ostree_manager/models/ostree_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('TrustedBinaries PATH-hijack resistance', () {
    test('resolves known system binaries to /usr/bin', () {
      expect(TrustedBinaries.resolve('pkexec'), '/usr/bin/pkexec');
      expect(TrustedBinaries.resolve('rpm-ostree'), '/usr/bin/rpm-ostree');
      expect(TrustedBinaries.resolve('/usr/bin/ostree'), '/usr/bin/ostree');
      expect(TrustedBinaries.resolve('systemctl'), '/usr/bin/systemctl');
    });

    test('rejects untrusted or relative executables', () {
      expect(() => TrustedBinaries.resolve('/tmp/evil'), throwsArgumentError);
      expect(() => TrustedBinaries.resolve('sh'), throwsArgumentError);
      expect(() => TrustedBinaries.resolve('bash'), throwsArgumentError);
      expect(() => TrustedBinaries.resolve('../rpm-ostree'), throwsArgumentError);
    });
  });

  group('InputValidator malicious input rejection', () {
    test('rejects negative or out-of-range deployment indices', () {
      expect(() => OstreeCommands.pin(-1), throwsArgumentError);
      expect(() => OstreeCommands.unpin(-5), throwsArgumentError);
      expect(() => OstreeCommands.pin(999), throwsArgumentError);
      expect(OstreeCommands.pin(0).args, ['admin', 'pin', '0']);
    });

    test('rejects package option injection, whitespace, control chars, traversal', () {
      for (final bad in [
        '--allow-inactive',
        '-y',
        '--reboot',
        '',
        '   ',
        'htop;id',
        'htop\ntmux',
        '../evil.rpm',
        'pkg with space',
        'pkg\x00null',
      ]) {
        expect(
          () => OstreeCommands.installPackages([bad]),
          throwsArgumentError,
          reason: 'Should reject package: $bad',
        );
      }
      final valid = OstreeCommands.installPackages(['htop', 'gcc-c++', 'python3.12']);
      expect(valid.args, ['install', '--', 'htop', 'gcc-c++', 'python3.12']);
    });

    test('rejects invalid or option-injected image refs', () {
      for (final bad in [
        '--experimental',
        '-b',
        '',
        'http://ghcr.io/ublue-os/bazzite:stable',
        'ostree-image-signed:docker://ghcr.io/../evil:stable',
        'ostree-image-signed:docker://ghcr.io/ublue-os/bazzite:stable --reboot',
        'ostree-image-signed:docker://evil@ghcr.io/ublue-os/bazzite:stable',
        'ostree-image-signed:docker://ghcr.io/UPPERCASE/bazzite:stable',
      ]) {
        expect(
          () => OstreeCommands.rebase(bad),
          throwsArgumentError,
          reason: 'Should reject image ref: $bad',
        );
      }

      const signed = 'ostree-image-signed:docker://ghcr.io/ublue-os/bazzite-nvidia:stable';
      const unsigned = 'ostree-unverified-registry:ghcr.io/ublue-os/bazzite-nvidia:stable';
      expect(InputValidator.isSignedImageRef(signed), isTrue);
      expect(InputValidator.isSignedImageRef(unsigned), isFalse);
      expect(OstreeCommands.rebase(signed).args, ['rebase', '--', signed]);
      expect(OstreeCommands.rebase(unsigned).args, ['rebase', '--', unsigned]);
    });

    test('rejects invalid kernel arguments and handles = in replace values safely', () {
      for (final bad in [
        '',
        '-delete=root',
        '--replace=root=foo',
        'quiet splash',
        'foo=bar\nbaz=1',
        'foo=bar\x00',
        '=noval',
      ]) {
        expect(
          () => OstreeCommands.appendKarg(bad),
          throwsArgumentError,
          reason: 'Should reject karg: $bad',
        );
      }
      final spec = OstreeCommands.replaceKarg('rootflags=subvol=root', 'rootflags=subvol=root2');
      expect(spec.args, ['kargs', '--delete=rootflags=subvol=root', '--append=rootflags=subvol=root2']);
    });

    test('rejects non-hex commit hashes in dbDiff', () {
      expect(() => OstreeCommands.dbDiff(fromCommit: '--help', toCommit: 'abcdef12'), throwsArgumentError);
      expect(() => OstreeCommands.dbDiff(fromCommit: 'not-a-hash', toCommit: 'abcdef12'), throwsArgumentError);
      expect(
        OstreeCommands.dbDiff(fromCommit: 'abcdef12', toCommit: '12345678').args,
        ['db', 'diff', '--', 'abcdef12', '12345678'],
      );
    });

    test('allowlists only known systemd timer units in setTimerEnabled', () {
      expect(() => OstreeCommands.setTimerEnabled('sshd.service', true), throwsArgumentError);
      expect(() => OstreeCommands.setTimerEnabled('--root=/tmp', false), throwsArgumentError);
      expect(
        OstreeCommands.setTimerEnabled('uupd.timer', true).args,
        ['enable', '--now', '--', 'uupd.timer'],
      );
    });
  });

  group('GHCR Link header SSRF & downgrade defense', () {
    test('allows same-host relative and HTTPS next links', () {
      final rel = GhcrService.parseNextLink(
        '</v2/ublue-os/bazzite/tags/list?n=1000&last=foo>; rel="next"',
        'ghcr.io',
      );
      expect(rel?.scheme, 'https');
      expect(rel?.host, 'ghcr.io');
      expect(rel?.path, '/v2/ublue-os/bazzite/tags/list');

      final abs = GhcrService.parseNextLink(
        '<https://ghcr.io/v2/ublue-os/bazzite/tags/list?n=1000>; rel="next"',
        'ghcr.io',
      );
      expect(abs?.host, 'ghcr.io');
    });

    test('rejects http:// downgrade, cross-host links, and userinfo tricks', () {
      expect(
        GhcrService.parseNextLink('<http://ghcr.io/v2/foo>; rel="next"', 'ghcr.io'),
        isNull,
      );
      expect(
        GhcrService.parseNextLink('<https://evil.example/v2/foo>; rel="next"', 'ghcr.io'),
        isNull,
      );
      expect(
        GhcrService.parseNextLink('<@evil.example/v2/foo>; rel="next"', 'ghcr.io'),
        isNull,
      );
      expect(
        GhcrService.parseNextLink('<https://user@ghcr.io/v2/foo>; rel="next"', 'ghcr.io'),
        isNull,
      );
    });
  });

  group('D-Bus security & error classification', () {
    test('accepts only unix: peer-to-peer transaction addresses', () {
      expect(
        InputValidator.validateDbusTransactionAddress('unix:abstract=/tmp/rpm-ostree-tx'),
        'unix:abstract=/tmp/rpm-ostree-tx',
      );
      expect(
        () => InputValidator.validateDbusTransactionAddress('tcp:host=127.0.0.1,port=1234'),
        throwsFormatException,
      );
    });

    test('classifies polkit denial and busy daemon as non-fallback errors', () {
      expect(RpmOstreeDbusClient.isNonFallbackError('org.freedesktop.PolicyKit1.Error.NotAuthorized'), isTrue);
      expect(RpmOstreeDbusClient.isNonFallbackError('Transaction in progress'), isTrue);
      expect(RpmOstreeDbusClient.isNonFallbackError('ServiceUnknown'), isFalse);
    });

    test('D-Bus mapper skips -- separator for package commands', () {
      final action = RpmOstreeDbusMapper.resolveAction(
        OstreeCommands.installPackages(['htop', 'tmux']),
      );
      expect(action?.method, RpmOstreeDbusMethod.pkgChange);
      expect(action?.packagesAdded, ['htop', 'tmux']);
    });
  });

  group('OstreeDeployment image reference parser (S4)', () {
    test('parses ostree-unverified-registry: without corrupting registry', () {
      final d = OstreeDeployment.fromJson({
        'checksum': 'abcdef1234567890',
        'container-image-reference': 'ostree-unverified-registry:ghcr.io/ublue-os/bazzite:stable',
      }, index: 0);
      expect(d.transport, 'ostree-unverified-registry:');
      expect(d.registry, 'ghcr.io');
      expect(d.repository, 'ublue-os/bazzite');
      expect(d.tag, 'stable');
    });

    test('strips @sha256: digest before parsing repository and tag', () {
      final d = OstreeDeployment.fromJson({
        'checksum': 'abcdef1234567890',
        'container-image-reference':
            'ostree-image-signed:docker://ghcr.io/ublue-os/bazzite:stable@sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
      }, index: 0);
      expect(d.registry, 'ghcr.io');
      expect(d.repository, 'ublue-os/bazzite');
      expect(d.tag, 'stable');
    });
  });

  group('Log sanitization', () {
    test('redacts Bearer tokens, Authorization headers, and ANSI escapes', () {
      final cleaned = InputValidator.sanitizeLogLine(
        '\x1B[31mError\x1B[0m: Authorization: Bearer eyJhbGciOi.secret.token',
      );
      expect(cleaned, isNot(contains('secret.token')));
      expect(cleaned, isNot(contains('\x1B')));
      expect(cleaned, contains('[REDACTED]'));
    });
  });
}
