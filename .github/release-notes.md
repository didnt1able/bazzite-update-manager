Bazzite Update Manager {{VERSION}} is available as a tarball installer, a Flatpak bundle, and an AppImage.

## Features

- View the booted, staged, and rollback deployments.
- Pin and unpin deployments.
- Check for updates, stage upgrades, roll back, or cancel a staged update.
- Compare packages between deployments.
- Rebase between stable, testing, and unstable, or to a dated build from GHCR.
- Manage layered packages and kernel arguments.
- Clean up old deployments and control automatic update timers.
- Follow operations in a live log.

## Verify downloads

Download `SHA256SUMS` together with the packages, then run:

```bash
sha256sum -c SHA256SUMS
```

## Tarball installer

```bash
tar xzf bazzite-ostree-manager-linux-x64.tar.gz && ./bazzite-ostree-manager/install.sh
```

This installs for the current user only, without root. Launch **Bazzite Update Manager** from the application menu or run `~/.local/bin/bazzite-ostree-manager`.

## Flatpak

```bash
flatpak remote-add --user --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
flatpak install --user ./bazzite-update-manager-{{VERSION}}-x86_64.flatpak
flatpak run io.github.didnt1able.BazziteUpdateManager
```

The Flatpak manages the host system, so host commands like `rpm-ostree` and `pkexec` run through `flatpak-spawn --host`.

## AppImage

```bash
chmod +x Bazzite_Update_Manager-{{VERSION}}-x86_64.AppImage && ./Bazzite_Update_Manager-{{VERSION}}-x86_64.AppImage
```

If FUSE is unavailable, run it with `--appimage-extract-and-run`:

```bash
./Bazzite_Update_Manager-{{VERSION}}-x86_64.AppImage --appimage-extract-and-run
```
