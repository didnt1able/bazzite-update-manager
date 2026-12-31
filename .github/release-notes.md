Bazzite Update Manager {{VERSION}} is available as a tarball installer and an AppImage (with `.zsync` delta updates for AppImageUpdate).

## What's new in {{VERSION}}

- **rpm-ostree D-Bus backend:** Reads status via D-Bus properties with live `PropertiesChanged` updates and runs upgrade, rollback, cleanup, package changes, and metadata refreshes over D-Bus (passwordless for active `wheel` users on Bazzite's polkit rules), with automatic CLI fallback.
- **Universal Update (`uupd`):** One-click "Update everything" action on the Updates page (passwordless via `uupd-manual.service` when available) with recent `journalctl` status.
- **Live progress & Cancel:** Cancel running D-Bus transactions or CLI commands directly from the top bar or Log page, with in-place progress bar redraws and throttled log updates.
- **Faster startup & status parsing:** Strips `base-commit-meta` before decoding, loads GHCR tags and package diffs lazily when their pages open, and batches systemd timer queries into a single `systemctl show` call.
- **Reliability & smaller downloads:** Single-instance desktop app, honest "Not checked yet" / cached-update status on Overview, clear exit-code messages (e.g., cancelled auth), subsetted variable fonts, trimmed demo fixtures, and zstd-compressed AppImage with AppImageUpdate `.zsync` support.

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

## AppImage

```bash
chmod +x Bazzite_Update_Manager-{{VERSION}}-x86_64.AppImage && ./Bazzite_Update_Manager-{{VERSION}}-x86_64.AppImage
```

If FUSE is unavailable, run it with `--appimage-extract-and-run`:

```bash
./Bazzite_Update_Manager-{{VERSION}}-x86_64.AppImage --appimage-extract-and-run
```

AppImageUpdate delta updates are embedded via `Bazzite_Update_Manager-{{VERSION}}-x86_64.AppImage.zsync`.
