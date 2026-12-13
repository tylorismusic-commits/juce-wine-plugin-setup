# Fedora 44/45 setup

> **Easiest current path:** use [START-HERE.md](START-HERE.md) and
> `juce-wine-setup.sh --type bsa-hub`. This page is the portable-bundle and
> manual reference.

This page is for setting up the BSA Hub and BSA plugins on Fedora.

There are two ways to get the setup:

1. **Use a prepared portable bundle** if someone built one for you.
2. **Build it yourself from your own BSA Hub installer** — see
   [FROM-SCRATCH.md](FROM-SCRATCH.md).

The bundle contains a repacked Hub and local installers, but **not** BSA
licenses. You still sign in with your own Black Salt Audio account and install
the products you own.

## Option A — portable bundle

The bundle is a file named:

```text
juce-wine-bundle.tar.zst
```

Get it onto the Fedora machine by USB, network share, or a private download.
Do not publish it: it contains Black Salt Audio's proprietary Hub binary.

Verify and extract it into a fresh directory:

```bash
mkdir -p ~/juce-wine-bundle
tar -xf juce-wine-bundle.tar.zst -C ~/juce-wine-bundle
cd ~/juce-wine-bundle

# if a .sha256 file was provided:
sha256sum -c juce-wine-bundle.tar.zst.sha256
```

If you downloaded the bundle from a private service, run the checksum command
from the same directory as the downloaded files before extracting.

Run the installer:

```bash
chmod +x install-bsa-fedora.sh
./install-bsa-fedora.sh --tray
```

Use `--tray` only if you use a Noctalia/Waybar-style StatusNotifier tray.
Otherwise omit it.

### What the installer does

- installs Fedora packages: `wine winetricks curl tar xz zstd python3 openssl
  xdg-utils`
- installs prebuilt yabridge 5.1.1 into `~/.local` if `yabridgectl` is missing
- installs the d2d1/dcomp-patched Wine into
  `~/.local/share/wine-d2d1-dcomp`
- creates `~/.wine-bsa`
- installs the repacked, signed Hub
- sets up the browser redirect used by Hub sign-in
- installs `~/.local/bin/reaper` with the Wine wrapper
- optionally installs the XEmbed → SNI tray bridge
- registers the BSA VST3 directory with yabridgectl

It needs `sudo` for the package step and internet access for any download it
still performs. The bundle may include the patched Wine tarball; if it does,
that download is skipped.

### After install

1. Launch **Black Salt Audio Hub** from the application menu, or:

   ```bash
   ~/.local/bin/run-bsa-hub.sh
   ```

2. Sign in through the browser.
3. Click **Install** for each product you own.
4. Create the Linux plugin links:

   ```bash
   bsa-sync
   # or: yabridgectl sync
   ```

5. Launch REAPER from the menu, or `~/.local/bin/reaper`.

If a product installer exits with `-1073741819`, follow
[BSA-INSTALLERS.md](BSA-INSTALLERS.md).

## Option B — no bundle, own Hub installer

Use [FROM-SCRATCH.md](FROM-SCRATCH.md). It installs the same pieces but starts
from the official Hub installer downloaded from your BSA account.

## Updating BSA products

- Install/update from the Hub normally.
- If later installs fail with `-1073741819`, run:

  ```bash
  ./bsa-auto-install.sh
  ```

  Then click Install for the failing product in the Hub. The script captures the
  installer, patches its JUCE renderer, and installs it headless. Restart the
  Hub afterwards so it activates the product.

## Troubleshooting

- **`dnf` says a package is missing** — refresh first:

  ```bash
  sudo dnf upgrade --refresh
  ```

- **Immutable Fedora (Silverblue/Kinoite)** — install inside a `toolbox` or
  container; the installer expects a normal writable Fedora Workstation.
- **No tray icon** — omit `--tray`, or restart the app after the bridge is
  running.
- **Hub says it cannot reach its install helper** — make sure the Hub is the
  one in `~/.wine-bsa`; launch it with `~/.local/bin/run-bsa-hub.sh`.
- **Hub is a white box** — see [HUB.md](HUB.md); the bundle should already
  include the repacked Hub.
- **A plugin is missing in REAPER** — run `bsa-sync`, then rescan/restart
  REAPER.
- **A plugin crashes on open** — launch REAPER with `~/.local/bin/reaper` and
  capture:

  ```bash
  YABRIDGE_DEBUG_LEVEL=2 ~/.local/bin/reaper > ~/reaper.log 2>&1
  grep -E "wine prefix|wine version|stack overflow|Unhandled|dcomp|d2d" ~/reaper.log | tail -60
  ```

  If the log says `wine version: 11.23`, the launcher bypassed the wrapper; use
  `~/.local/bin/reaper`.

## Arch

For Arch, use [ARCH.md](ARCH.md) and `install-bsa-arch.sh`; the bundle layout is
the same.
