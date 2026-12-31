# Security Policy

## Supported Versions

Only the latest released minor version of **Bazzite Update Manager** receives security fixes.

| Version | Supported |
| ------- | --------- |
| 1.4.x   | Yes       |
| < 1.4.0 | No        |

## Security Architecture

- **No root GUI:** The Flutter UI runs strictly as the unprivileged desktop user.
- **D-Bus & PolicyKit:** Routine `rpm-ostree` status reads and supported transactions (`Upgrade`, `Rollback`, `Cleanup`, `PkgChange`, `RefreshMd`) run over `org.projectatomic.rpmostree1` with `allow-interactive-authorization` governed by Bazzite's PolicyKit rules.
- **Hardened CLI/pkexec fallback:** Operations requiring CLI (`rebase`, `kargs`, `ostree admin pin`, timer toggles) invoke absolute binary paths under `/usr/bin/` with a minimal sanitized environment (stripping `LD_LIBRARY_PATH` / `LD_PRELOAD`), strict input allowlisting, leading-`-` rejection, and `--` option terminators.
- **Signed OCI images:** Rebasing to any reference that does not begin with `ostree-image-signed:` displays an explicit security warning explaining that cryptographic signature verification will be bypassed.
- **Registry fetches:** GHCR tag queries enforce HTTPS-only, same-host pagination links (preventing Bearer token leakage), disabled cross-host redirects, per-request timeouts, and response byte caps.
- **Release supply chain:** GitHub Actions are pinned to immutable commit SHAs, build and publish jobs are separated with least-privilege permissions, AppImage build tools (`appimagetool` and `type2-runtime`) are SHA-256 verified, and releases include `SHA256SUMS` and GitHub Artifact Attestations (SLSA build provenance).

## Verifying Releases

1. Verify checksums:
   ```bash
   sha256sum -c SHA256SUMS
   ```
2. Optionally verify GitHub build provenance (requires `gh`):
   ```bash
   gh attestation verify Bazzite_Update_Manager-<version>-x86_64.AppImage --repo didnt1able/bazzite-update-manager
   ```

## Reporting a Vulnerability

Please report suspected security vulnerabilities privately via [GitHub Security Advisories](https://github.com/didnt1able/bazzite-update-manager/security/advisories/new) on `didnt1able/bazzite-update-manager` rather than opening a public issue.
