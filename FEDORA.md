# Fedora 44/45: BSA Hub + plugins

This is the quickest path. It installs Fedora's Wine, prebuilt yabridge, the
patched d2d1/dcomp Wine, a repacked signed Hub, and the BSA plugin prefix.

On Arch, use [ARCH.md](ARCH.md) and `./install-bsa-arch.sh` instead; the bundle
layout is the same.

> **Do not publish the bundle repo publicly.** The bundle contains Black Salt
> Audio's proprietary Hub binary. Keep the bundle repo private and use it only
> for your own machines.

## Option A — copy the bundle with a USB stick

On the machine that built the bundle:

```bash
ls -lh juce-wine-bundle.tar.zst
sha256sum juce-wine-bundle.tar.zst
```

Copy that file to the Fedora PC. Then:

```bash
sha256sum ~/juce-wine-bundle.tar.zst      # compare with the output above
mkdir -p ~/juce-wine-bundle
tar -xf ~/juce-wine-bundle.tar.zst -C ~/juce-wine-bundle
cd ~/juce-wine-bundle
chmod +x install-bsa-fedora.sh
./install-bsa-fedora.sh --tray
```

## Option B — private GitHub release

On the machine that built the bundle (requires `gh`):

```bash
gh repo create bsa-wine-bundle --private --description "BSA Wine bundle (private)"
sha256sum juce-wine-bundle.tar.zst > juce-wine-bundle.tar.zst.sha256
gh release create v4 \
  juce-wine-bundle.tar.zst juce-wine-bundle.tar.zst.sha256 \
  -R tylorismusic-commits/bsa-wine-bundle \
  -t "BSA Wine bundle v4" \
  -n "Private bundle for Fedora 44/45"
```

On Fedora:

```bash
sudo dnf install -y gh
gh auth login
mkdir -p ~/juce-wine-bundle && cd ~/juce-wine-bundle
gh release download v4 -R tylorismusic-commits/bsa-wine-bundle \
  -p 'juce-wine-bundle.tar.zst*'
sha256sum -c juce-wine-bundle.tar.zst.sha256
tar -xf juce-wine-bundle.tar.zst -C .
chmod +x install-bsa-fedora.sh
./install-bsa-fedora.sh --tray
```

## Option C — build on Fedora from the official Hub installer

Use this if you do not want to move a bundle at all. It needs more manual steps:

1. Clone this repo on Fedora.
2. Install Fedora Wine and prebuilt yabridge 5.1.1 (see the README).
3. Download the official BSA Hub installer from your Black Salt Audio account.
4. Install the Hub into `~/.wine-eloy` (or any prefix) under Wine.
5. Run `build-hub-unpacked.sh` with:
   ```bash
   HUB_SRC_PREFIX="$HOME/.wine-eloy" WINEPREFIX="$HOME/.wine-bsa" \
     ./build-hub-unpacked.sh
   ```
   This needs a .NET SDK 10, `python3`, `java`, `openssl`, and network access.
6. Continue with the normal `install-bsa-fedora.sh` steps for the prefix and
   launchers, or run `run-bsa-hub.sh` directly.

Option A or B is strongly preferred.

## What the installer does

- `dnf install wine winetricks curl tar xz zstd python3 openssl xdg-utils`
- installs prebuilt yabridge 5.1.1 into `~/.local`
- installs the patched Wine into `~/.local/share/wine-d2d1-dcomp`
- creates `~/.wine-bsa`
- installs the repacked, signed Hub into `~/.wine-bsa`
- sets up the Wine browser redirect used by Hub sign-in
- installs a `~/.local/bin/reaper` wrapper with `WINELOADER`
- optionally installs the XEmbed → SNI tray bridge
- registers `~/.wine-bsa/.../VST3` with `yabridgectl`

## After install

1. Launch **Black Salt Audio Hub** from the app menu, or:
   ```bash
   ~/.local/bin/run-bsa-hub.sh
   ```
2. Sign in through the browser.
3. Click **Install** for each BSA product.
4. Create the plugin links:
   ```bash
   bsa-sync   # or: yabridgectl sync
   ```
5. Launch REAPER from the menu (the desktop entry uses the wrapper).

## Troubleshooting

- **`dnf` package missing**: Fedora 44/45 ship `wine` 11.23 and `winetricks`.
  If your mirror is stale, `sudo dnf upgrade --refresh` first.
- **Immutable Fedora (Silverblue/Kinoite)**: `dnf` installs will fail. Tell me
  and I'll provide an `rpm-ostree`/toolbox variant.
- **No tray icon**: re-run without `--tray`, or restart the app after the bridge
  is running.
- **Hub install says helper unreachable**: make sure the Hub starts from
  `~/.wine-bsa` (the installer's launcher does), then retry.
- **yabridgectl can't find libs**: the installer uses the prebuilt yabridge in
  `~/.local/share/yabridge`; check `yabridgectl --version`.
