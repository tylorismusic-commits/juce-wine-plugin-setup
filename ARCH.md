# Arch Linux: the setup used on this machine

This is the exact Arch-side counterpart to [FEDORA.md](FEDORA.md).

The verified machine uses:

| Component | Version |
| --- | --- |
| System Wine | `wine-staging 11.23-1` |
| yabridge | `5.1.1-57-gb580a9f7` (`yabridgectl-git 5.1.1.r57`) |
| DXVK (non-BSA prefix) | 2.7.1 |
| Patched Wine (BSA prefix) | `wine-d2d1-dcomp-11.0-1428-g72a2955fc3` |
| .NET SDK (Hub build only) | 10.0.405, user-local in `~/.dotnet-sdk` |
| Hub | 1.28.5, repacked + signed |

## Which path?

| Situation | Do this |
| --- | --- |
| Another Arch PC, want one command | Use the bundle + `install-bsa-arch.sh` |
| This machine, BSA already installed | Run `setup-bsa-prefix.sh` |
| Fresh machine, own BSA account | [FROM-SCRATCH.md](FROM-SCRATCH.md) with Arch packages |

## A. One command from the bundle

Build the bundle on a machine that already has the repacked Hub:

```bash
./make-bundle.sh
```

Copy `juce-wine-bundle.tar.zst` to the target Arch PC, then:

```bash
mkdir -p ~/juce-wine-bundle
tar -xf juce-wine-bundle.tar.zst -C ~/juce-wine-bundle
cd ~/juce-wine-bundle
chmod +x install-bsa-arch.sh
./install-bsa-arch.sh --tray
```

The installer:

1. `pacman -S wine-staging winetricks curl tar xz zstd python python-xlib
   python-dbus python-gobject openssl xdg-utils`
2. installs `yabridge` + `yabridgectl` from the Arch repos if missing
3. installs the patched Wine into `~/.local/share/wine-d2d1-dcomp`
4. creates `~/.wine-bsa`
5. installs the repacked, signed Hub
6. installs the browser redirect, `wine-prefix-router`, REAPER wrapper, and
   optionally the tray bridge
7. registers `~/.wine-bsa/.../VST3` with `yabridgectl`

Then launch the Hub, sign in, click **Install** for each product, and run:

```bash
bsa-sync   # or: yabridgectl sync
```

## B. Manual setup (the layout used here)

### Packages

```bash
sudo pacman -S --needed \
  wine-staging winetricks curl tar xz zstd python \
  python-xlib python-dbus python-gobject openssl xdg-utils \
  yabridge yabridgectl
```

The verified build used the git yabridge instead of the release package:

```bash
# AUR helper (paru/yay); use either this or the extra/yabridge packages above
paru -S yabridge-git yabridgectl-git
```

The two prefixes:

| Prefix | Wine | Contents |
| --- | --- | --- |
| `~/.wine-eloy` | system `wine-staging` | Eloy, Zenbox, Drumforge, original Hub install (repack source) |
| `~/.wine-bsa` | patched d2d1/dcomp Wine | BSA Hub, Mix Bus, Clipper, CR-1, licenses |

### Patched Wine

```bash
./install-wine-d2d.sh
```

This also installs `~/.local/bin/wine-prefix-router`, which sends only
`WINEPREFIX=~/.wine-bsa` to the patched Wine.

### DXVK 2.7.1 for the non-BSA prefix

Only needed for the JUCE plugins in `~/.wine-eloy` (Eloy, Zenbox, etc.):

```bash
WINEPREFIX="$HOME/.wine-eloy" winetricks -q dxvk2071
```

The BSA prefix does **not** need DXVK; the patched Wine's wined3d path is what
we verified.

### Repack the Hub

If the official Hub is already installed in `~/.wine-eloy`:

```bash
HUB_SRC_PREFIX="$HOME/.wine-eloy" WINEPREFIX="$HOME/.wine-bsa" \
  ./build-hub-unpacked.sh
```

This extracts the single-file Hub, patches Avalonia, merges the native runtime
entries, installs into `~/.wine-bsa`, and signs the apphost so the install
helper accepts it.

### Move the BSA plugins/licenses

```bash
./setup-bsa-prefix.sh
```

This copies Mix Bus/Clipper/licenses/Hub data into `~/.wine-bsa` and registers
the VST3 directory. It does **not** copy the original single-file Hub source.

### Launchers

The Fedora installer's launcher blocks are identical on Arch; the manual
equivalent is:

```bash
mkdir -p ~/.local/bin
cp run-bsa-hub.sh wine-prefix-router ~/.local/bin/
chmod +x ~/.local/bin/run-bsa-hub.sh ~/.local/bin/wine-prefix-router
```

Hub sign-in needs the browser redirect:

```bash
PREFIX="$HOME/.wine-bsa" ./install-browser-handler.sh
```

REAPER wrapper:

```bash
cat > ~/.local/bin/reaper <<'EOF'
#!/bin/sh
export DXVK_CONFIG="dxgi.enableDummyCompositionSwapchain = True"
if [ -x "$HOME/.local/bin/wine-prefix-router" ]; then
    export WINELOADER="$HOME/.local/bin/wine-prefix-router"
    unset WINESERVER
fi
exec /usr/lib/REAPER/reaper "$@"
EOF
chmod +x ~/.local/bin/reaper
```

### yabridge

```bash
yabridgectl add "$HOME/.wine-bsa/drive_c/Program Files/Common Files/VST3"
bsa-sync   # or: yabridgectl sync
readlink ~/.vst3/yabridge/BSAClipper.vst3/Contents/x86_64-win/BSAClipper.vst3
# must point into ~/.wine-bsa
```

### Tray icon (Noctalia/Wayland)

Follow [TRAY.md](TRAY.md), or let the bundle installer do it:

```bash
./install-bsa-arch.sh --tray    # or the manual bridge steps in TRAY.md
```

## Verify

| Check | Expected |
| --- | --- |
| `run-bsa-hub.sh` | Hub renders, sign-in opens the browser |
| Hub → Mix Bus / Clipper / CR-1 | **Manage** with activation check |
| yabridge log when loading a BSA plugin | `wine prefix ~/.wine-bsa`, `wine version 11.0-1428…` |
| REAPER wrapper | BSA plugins use patched Wine, Eloy/Zenbox use system Wine |
| `readlink ~/.vst3/yabridge/...` | points into `~/.wine-bsa` |

## Arch notes

- `wine-staging` is deliberate. The distro `wine` package may behave differently
  with the BSA installers.
- The verified yabridge is the development build. If release yabridge 5.1.1
  misbehaves, switch to `yabridge-git`/`yabridgectl-git`.
- DXVK **2.7.1** is pinned for the non-BSA prefix. 3.x can GPU-hang BSA; 2.6.1
  loses mouse input in JUCE 8.0.12 UIs.
- The patched Wine is 11.0; the system prefix is 11.23. Do not run the patched
  Wine against `~/.wine-eloy` (it drops font registrations and changes the
  prefix). Keep it on `~/.wine-bsa` only.
- If you ever need to repair the Hub fonts after a mistaken prefix upgrade:
  `./fix-eloy-fonts.sh`.
