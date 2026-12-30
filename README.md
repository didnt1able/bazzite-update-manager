<div align="center">
  <img src="packaging/bazzite-ostree-manager.svg" alt="" width="72" height="72">
  <h1>Bazzite Update Manager</h1>
  <p>A modern Flutter desktop app for managing Bazzite <code>rpm-ostree</code> deployments.</p>
  <p>
    <a href="https://github.com/didnt1able/bazzite-update-manager/releases">Releases</a> ·
    <a href="#install">Install</a> ·
    <a href="#build-from-source">Build from source</a> ·
    <a href="LICENSE">MIT License</a>
  </p>
</div>

Bazzite Update Manager puts everyday system management in one place: see which deployment you're running, pin a version you want to keep, install updates, roll back, or switch between release channels. Most changes are staged as a new deployment and take effect after you reboot.

## Screenshots

<table>
  <tr>
    <td width="50%" align="center"><a href="docs/screenshots/overview.png"><img src="docs/screenshots/overview.png" alt="Overview showing the running and staged deployments"></a><br><b>Overview</b></td>
    <td width="50%" align="center"><a href="docs/screenshots/updates.png"><img src="docs/screenshots/updates.png" alt="Updates, rollback, cleanup, and package comparison"></a><br><b>Updates</b></td>
  </tr>
  <tr>
    <td width="50%" align="center"><a href="docs/screenshots/rebase.png"><img src="docs/screenshots/rebase.png" alt="Rebase to a release channel or dated build"></a><br><b>Rebase</b></td>
    <td width="50%" align="center"><a href="docs/screenshots/settings.png"><img src="docs/screenshots/settings.png" alt="Automatic update settings and system information"></a><br><b>Settings</b></td>
  </tr>
</table>

Screenshots were taken in demo mode.

## Features

- **Deployments:** View the booted, staged, and rollback deployments with their versions, dates, and image details. Expand a deployment to see its digests and other metadata.
- **Pin and unpin:** Keep a deployment from being removed by pinning it, and unpin it when you no longer need it.
- **Updates and rollback:** Check for updates, stage an upgrade, reboot into a staged deployment, roll back to the previous deployment, or cancel a staged update.
- **Package comparison:** Compare added, removed, upgraded, and downgraded packages between deployments, with search and filters.
- **Rebase:** Switch between the stable, testing, and unstable channels, choose a dated build from GitHub Container Registry (GHCR), or enter a custom image reference.
- **Layered packages:** Install and remove RPM packages and reset base package overrides.
- **Kernel arguments:** View, add, replace, and remove kernel arguments.
- **Cleanup:** Remove old rollback deployments, cached metadata, and temporary base files.
- **Automatic updates:** Enable or disable the `uupd.timer` and `rpm-ostreed-automatic.timer` systemd timers.
- **Live log:** Follow the output of operations as they run.

## Install

Three packages are available: a per-user tarball installer, a Flatpak bundle,
and an AppImage. If the prebuilt files are not available from
[GitHub Releases](https://github.com/didnt1able/bazzite-update-manager/releases),
you can create all of them as described under
[Build packages](#build-packages).

### Tarball installer

Download `bazzite-ostree-manager-linux-x64.tar.gz`, then run:

```bash
cd ~/Downloads
tar xzf bazzite-ostree-manager-linux-x64.tar.gz
./bazzite-ostree-manager/install.sh
```

No root access is needed to install. The installer copies the app to
`~/.local/share/bazzite-ostree-manager`, adds **Bazzite Update Manager** to
your application menu, and creates the `~/.local/bin/bazzite-ostree-manager`
command. Run the same steps with a newer archive to upgrade.

### Flatpak

The Flatpak uses the Freedesktop runtime from Flathub:

```bash
cd ~/Downloads
flatpak remote-add --user --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
flatpak install --user ./bazzite-update-manager-1.2.0-x86_64.flatpak
flatpak run io.github.didnt1able.BazziteUpdateManager
```

To remove it:

```bash
flatpak uninstall --user io.github.didnt1able.BazziteUpdateManager
```

Because it needs to manage the host operating system with `rpm-ostree`,
`ostree`, and `systemctl`, the Flatpak can run commands on the host through
`flatpak-spawn --host`. This gives the app broad access to the host, so install
packages only from sources you trust.

### AppImage

```bash
cd ~/Downloads
chmod +x Bazzite_Update_Manager-1.2.0-x86_64.AppImage
./Bazzite_Update_Manager-1.2.0-x86_64.AppImage
```

If FUSE is unavailable, run it with `--appimage-extract-and-run`:

```bash
./Bazzite_Update_Manager-1.2.0-x86_64.AppImage --appimage-extract-and-run
```

## Build from source

You need [Flutter](https://docs.flutter.dev/get-started/install/linux/desktop) with Linux desktop support, clang, CMake, Ninja, pkg-config, and the GTK 3 development libraries. The project is built and tested with Flutter 3.50.4 (Dart 3.14.4). Check your setup with `flutter doctor`.

```bash
git clone https://github.com/didnt1able/bazzite-update-manager.git
cd bazzite-update-manager
flutter pub get
flutter build linux --release
```

Run the built app, keeping the entire bundle directory together:

```bash
./build/linux/x64/release/bundle/bazzite-ostree-manager
```

To install your own build for the current user:

```bash
mkdir -p packaging/bundle
cp -a build/linux/x64/release/bundle/. packaging/bundle/
bash packaging/install.sh
```

For development:

```bash
flutter run -d linux
flutter analyze
flutter test
```

### Build packages

Install `flatpak` and `flatpak-builder`, then run:

```bash
./scripts/package-all.sh
```

This builds the Flutter release and writes the tarball, AppImage, Flatpak, and
`SHA256SUMS` to `build/packages/`. The script installs the required
Freedesktop runtime and SDK from Flathub if needed. For the AppImage, it uses
`appimagetool` from your PATH or downloads it if necessary; set
`APPIMAGETOOL` to use a different executable.

To package an existing Flutter build into another directory:

```bash
./scripts/package-all.sh --skip-build /path/to/output
```

The AppImage alone can be built with
`packaging/appimage/build-appimage.sh`. The Flatpak manifest is
[`packaging/flatpak/io.github.didnt1able.BazziteUpdateManager.yml`](packaging/flatpak/io.github.didnt1able.BazziteUpdateManager.yml).

## Administrator permissions

Run the app as your normal user. Reading deployment status and kernel arguments does not require administrator access. Operations that change the system, such as pinning, updating, rolling back, rebasing, changing packages or kernel arguments, and cleaning up, run through **PolicyKit (`pkexec`)**. Your desktop's authentication agent asks for authorization, and the app never asks for or stores your password. Rebooting uses `systemctl reboot`, which follows your system's own authorization policy.

Inside the Flatpak, the app runs host commands as
`flatpak-spawn --host <command>`; privileged commands become
`flatpak-spawn --host pkexec <command>`, so authentication still happens on
the host.

## Demo mode

To explore the interface without Bazzite and without changing your system, run one of:

```bash
flutter run -d linux --dart-entrypoint-args=--demo
./build/linux/x64/release/bundle/bazzite-ostree-manager --demo
```

Demo mode reads the sanitized sample data in [`test/fixtures/`](test/fixtures/), which is also included in newly built bundles. Actions are simulated. To use a different fixture directory, pass `--demo --fixtures=/path/to/fixtures`. Add `--page=rebase` (or `overview`, `updates`, `packages`, `kargs`, `settings`, or `log`) to open a specific page.

You can also run the packaged versions in demo mode:

```bash
flatpak run io.github.didnt1able.BazziteUpdateManager --demo
./Bazzite_Update_Manager-1.2.0-x86_64.AppImage --demo
```

## Status

Command construction and parsing are unit-tested against `rpm-ostree` output, and widget tests check that each page renders. The app has been run on real Bazzite: it launched and read the live system status on the author's machine. Real pin, upgrade, and rebase actions have not yet been exercised end-to-end in testing. Bug reports are welcome in [Issues](https://github.com/didnt1able/bazzite-update-manager/issues).

## License

Released under the [MIT License](LICENSE). The bundled Inter and JetBrains Mono fonts are distributed under the SIL Open Font License; see [`assets/fonts/`](assets/fonts/).

Bazzite Update Manager is an independent project and is not affiliated with Bazzite or Universal Blue.
