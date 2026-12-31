Bazzite Update Manager {{VERSION}} is available as a tarball installer and a zstd-compressed AppImage (with `.zsync` delta updates for AppImageUpdate).

## What's new in {{VERSION}}

1.4.1 fixes install.sh in the tarball.

### Security hardening
- **Strict input validation & option-injection defense:** Validates deployment indices, RPM package names, OCI/OSTree image references, kernel arguments, commit hashes, and systemd timer units (strict allowlist), rejects leading `-` arguments, and passes `--` option terminators.
- **Unsigned rebase warning:** Clearly warns before rebasing to any image reference that does not use `ostree-image-signed:`.
- **PATH-hijack resistance & sanitized child environment:** Resolves `/usr/bin/pkexec`, `/usr/bin/rpm-ostree`, `/usr/bin/ostree`, `/usr/bin/systemctl`, `/usr/bin/journalctl`, and `/usr/bin/uupd` by absolute path and strips `LD_LIBRARY_PATH` / `LD_PRELOAD` from child processes.
- **Hardened GHCR & D-Bus handling:** Enforces HTTPS-only same-host pagination links (preventing Bearer token leakage), per-request timeouts, response byte caps, `unix:`-only D-Bus transaction addresses, truthful cancel/exit handling (cancels `rpm-ostree` via the daemon instead of signalling setuid `pkexec`), and log redaction/ANSI stripping.
- **Supply-chain & installer hardening:** Pins all GitHub Actions to commit SHAs, separates build and publish jobs with least-privilege permissions, SHA-256 verifies both `appimagetool` and pinned `type2-runtime` (`20251108`), adds SLSA build provenance attestations, adds `SECURITY.md` and Dependabot, enables full RELRO + `_FORTIFY_SOURCE=2` + stack-protector on the Linux runner, and makes `install.sh` atomic with safe Desktop Entry `Exec=` quoting.

### Performance, size & UI polish
- **Smaller packages & faster UI:** Splits Dart debug symbols (`--split-debug-info`), strips the C++ runner, tunes AppImage `zstd` compression (level 22, 1 MiB blocks), uses reproducible `gzip -9n` tarballs, parallelizes startup fetches, scopes `AppShell` and `LogPage` rebuilds, and caches filtered diff/tag lists per build.
- **WCAG AA contrast & layout fixes:** Raises muted text and destructive button contrast to pass WCAG AA, aligns equal-height card rows on Rebase, Updates, and Packages, adds scrollbars and fixes clipped buttons in Dated Builds, dims disabled controls during busy states, and adds inline validation feedback.

## Verify downloads

Download `SHA256SUMS` together with the packages, then run:

```bash
sha256sum -c SHA256SUMS
```

You can also verify the GitHub build provenance attestation with `gh`:

```bash
gh attestation verify Bazzite_Update_Manager-{{VERSION}}-x86_64.AppImage --repo didnt1able/bazzite-update-manager
```

## Tarball installer

```bash
tar xzf bazzite-ostree-manager-linux-x64.tar.gz && ./bazzite-ostree-manager/install.sh
```

This installs for the current user only, without root. Launch **Bazzite Update Manager** from the application menu or run `~/.local/bin/bazzite-ostree-manager`.

## AppImage

```bash
chmod +x Bazzite_Update_Manager-{{VERSION}}-x86_64.AppImage && ./Bazzite_Update_Manager-{{VERSION}}-x86_64.AppImage
```

If FUSE is unavailable, run it with `--appimage-extract-and-run`:

```bash
./Bazzite_Update_Manager-{{VERSION}}-x86_64.AppImage --appimage-extract-and-run
```

AppImageUpdate delta updates are embedded via `Bazzite_Update_Manager-{{VERSION}}-x86_64.AppImage.zsync`.
