# Bazzite Update Manager

A clean, modern Flutter Linux desktop GUI for managing Bazzite `rpm-ostree` deployments, updates, rebases, layered packages, kernel arguments, and `uupd`.

![Overview](docs/screenshots/overview.png)

## Features

- **Deployments & Pinning:** Inspect booted, staged, and rollback deployments, pin or unpin builds, and see cached updates from `rpm-ostreed`.
- **D-Bus backend with CLI fallback:** Reads deployment status via `org.projectatomic.rpmostree1` with live `PropertiesChanged` signals and runs upgrades, rollbacks, cleanup, package changes, and metadata refreshes over D-Bus. On Bazzite's default polkit rules, active `wheel` users can run these without a password prompt; rebase, kernel arguments, and pinning continue to prompt via `pkexec`.
- **Universal Update (`uupd`):** Trigger a full system update (OS image, Flatpaks, Distrobox, and Homebrew) from the Updates page, using `uupd-manual.service` passwordlessly when available, alongside recent `journalctl` status.
- **Rebase & Dated Builds:** Switch between `stable`, `testing`, and `unstable`, or pick any dated build fetched lazily from GHCR.
- **Packages & Kernel Args:** Layer or remove RPM packages, reset overrides, and append, replace, or delete kernel arguments.
- **Live Progress & Cancel:** Stream D-Bus transaction progress or CLI output in a dedicated Log view and cancel running operations at any time.
- **Single-instance & Lightweight:** Re-presents the existing window if launched twice, strips unused `base-commit-meta` blobs before parsing, and subsets bundled fonts.

## Install

Download the latest release from [GitHub Releases](https://github.com/didnt1able/bazzite-update-manager/releases/latest).

### AppImage (with AppImageUpdate support)

```bash
chmod +x Bazzite_Update_Manager-1.4.1-x86_64.AppImage
./Bazzite_Update_Manager-1.4.1-x86_64.AppImage
```

If FUSE is unavailable, pass `--appimage-extract-and-run`.
Releases include a `.zsync` file and embedded update information so `AppImageUpdate` can fetch delta updates directly from GitHub Releases.

### Tarball installer (user-local, no root)

```bash
tar xzf bazzite-ostree-manager-linux-x64.tar.gz && ./bazzite-ostree-manager/install.sh
```

Then launch **Bazzite Update Manager** from your application menu or run `~/.local/bin/bazzite-ostree-manager`.

## Build from source

Requires Flutter (Linux desktop enabled) and GTK 3 development libraries:

```bash
flutter pub get
flutter analyze
flutter test
flutter build linux --release
./scripts/package-all.sh --skip-build build/packages
```

## Demo mode

To explore the interface without Bazzite and without changing your system:

```bash
./build/linux/x64/release/bundle/bazzite-ostree-manager --demo
./Bazzite_Update_Manager-1.4.1-x86_64.AppImage --demo
```

Pass `--page=updates` (or `overview`, `rebase`, `packages`, `kargs`, `settings`, `log`) to open a specific page, or `--demo-op` to preview the live progress bar and Cancel controls.

## Status

Status parsing, D-Bus value mapping and action routing, batched `systemctl show` parsing, carriage-return progress splitting, lazy loading, cancellation, and all UI pages are unit- and widget-tested. Live `rpm-ostreed` D-Bus transactions and real mutating actions on Bazzite hardware should be treated as newly introduced in v1.4.0 — bug reports are welcome in [Issues](https://github.com/didnt1able/bazzite-update-manager/issues).

## License

Released under the [MIT License](LICENSE). The bundled Inter and JetBrains Mono fonts are distributed under the SIL Open Font License; see [`assets/fonts/`](assets/fonts/).

Bazzite Update Manager is an independent project and is not affiliated with Bazzite or Universal Blue.

## Security

See [SECURITY.md](SECURITY.md) for the security architecture (D-Bus/PolicyKit, input validation, signed OCI image warnings, SHA-256 verification, and SLSA build provenance attestations) and vulnerability reporting.
