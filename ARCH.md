# Arch Linux setup

> **Easiest current path:** use [START-HERE.md](START-HERE.md) and the wizard.
> This page is the reference package/version and manual setup guide.

This is the reference Arch configuration for the BSA patched-Wine setup. It also
works for other Arch-based distributions with the same packages.

Reference versions:

| Component | Version |
| --- | --- |
| System Wine | `wine-staging 11.23` |
| yabridge | 5.1.1 or newer (`yabridgectl-git` also works) |
| DXVK for non-BSA prefix | 2.7.1 |
| Patched Wine for BSA | `wine-d2d1-dcomp-11.0-1428-g72a2955fc3` |
| .NET SDK (Hub build only) | 10.x, user-local in `~/.dotnet-sdk` |
| Hub | 1.28.5, repacked and signed locally |

## Choose a path

| Situation | Do this |
| --- | --- |
| You have a portable bundle | `install-bsa-arch.sh` |
| BSA is already installed in another prefix | `setup-bsa-prefix.sh` |
| Fresh machine, own BSA account | [FROM-SCRATCH.md](FROM-SCRATCH.md) with the Arch packages below |

## Portable bundle

Build a bundle on a machine that already has the repacked Hub:

```bash
./make-bundle.sh
```

Copy `juce-wine-bundle.tar.zst` to the target Arch machine, then:

```bash
mkdir -p ~/juce-wine-bundle
tar -xf juce-wine-bundle.tar.zst -C ~/juce-wine-bundle
cd ~/juce-wine-bundle
chmod +x install-bsa-arch.sh
./install-bsa-arch.sh --tray
```

The installer:

- installs `wine-staging`, `winetricks`, `curl`, `tar`, `xz`, `zstd`,
  `python`, `python-xlib`, `python-dbus`, `python-gobject`, `openssl`,
  `xdg-utils`
- installs `yabridge`/`yabridgectl` from the Arch repos if missing
- installs the patched Wine into `~/.local/share/wine-d2d1-dcomp`
- creates `~/.wine-bsa`
- installs the repacked, signed Hub
- installs the browser redirect, router, REAPER wrapper, and optionally the tray
  bridge
- registers the BSA VST3 directory with yabridgectl

Then launch the Hub, sign in, install products, and run `bsa-sync`.

## Manual setup

### Packages

```bash
sudo pacman -S --needed \
  wine-staging winetricks curl tar xz zstd python \
  python-xlib python-dbus python-gobject openssl xdg-utils \
  yabridge yabridgectl
```

The tested build used the git yabridge. If the release package misbehaves:

```bash
paru -S yabridge-git yabridgectl-git
```

Use one or the other, not both at the same time.

### Prefix layout

| Prefix | Wine | Contents |
| --- | --- | --- |
| `~/.wine-eloy` | system `wine-staging` | Eloy Drums, AudioLoom, Eventide, Drumforge, other non-BSA JUCE plugins (name is historical) |
| `~/.wine-bsa` | patched d2d1/dcomp Wine | BSA Hub and BSA plugins |

`wine-prefix-router` routes yabridge hosts by prefix.

### Patched Wine

```bash
./install-wine-d2d.sh
```

This installs the patched Wine and `~/.local/bin/wine-prefix-router`.

### DXVK for the non-BSA prefix

For JUCE plugins in `~/.wine-eloy`:

```bash
WINEPREFIX="$HOME/.wine-eloy" winetricks -q dxvk2071
```

The BSA prefix does not need DXVK; its patched Wine uses the WineD3D path that
was tested here.

### Hub

If the official Hub is already installed in `~/.wine-eloy`:

```bash
HUB_SRC_PREFIX="$HOME/.wine-eloy" WINEPREFIX="$HOME/.wine-bsa" \
  ./build-hub-unpacked.sh
```

If not, use [FROM-SCRATCH.md](FROM-SCRATCH.md).

### Move existing BSA plugins/licenses

```bash
./setup-bsa-prefix.sh
```

This copies BSA bundles, licenses, and Hub data into `~/.wine-bsa` and registers
the VST3 directory.

### Launchers

```bash
mkdir -p ~/.local/bin
cp run-bsa-hub.sh wine-prefix-router ~/.local/bin/
chmod +x ~/.local/bin/run-bsa-hub.sh ~/.local/bin/wine-prefix-router
```

Browser redirect for Hub sign-in:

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
fi
for c in /opt/REAPER/reaper /usr/lib/REAPER/reaper /usr/local/bin/reaper /usr/bin/reaper; do
    [ -x "$c" ] && exec "$c" "$@"
done
echo "REAPER binary not found" >&2
exit 1
EOF
chmod +x ~/.local/bin/reaper
```

### yabridge

```bash
yabridgectl add "$HOME/.wine-bsa/drive_c/Program Files/Common Files/VST3"
yabridgectl sync
readlink ~/.vst3/yabridge/BSAClipper.vst3/Contents/x86_64-win/BSAClipper.vst3
# must point into ~/.wine-bsa
```

### Tray icon

See [TRAY.md](TRAY.md), or use `install-bsa-arch.sh --tray`.

## Verify

| Check | Expected |
| --- | --- |
| `run-bsa-hub.sh` | Hub renders; sign-in opens the browser |
| Hub library | BSA products show **Manage** with activation checks |
| yabridge log for a BSA plugin | `wine prefix ~/.wine-bsa`, `wine version 11.0-1428…` |
| REAPER wrapper | BSA uses patched Wine; other plugins use system Wine |
| `readlink ~/.vst3/yabridge/...` | points into `~/.wine-bsa` |

## Notes

- `wine-staging` is deliberate; other Wine packages may behave differently with
  the BSA installers.
- DXVK 2.7.1 is deliberate for the non-BSA prefix. 3.x can GPU-hang BSA; 2.6.1
  can lose mouse input in JUCE 8.0.12 UIs.
- The patched Wine is 11.0. Do not run it against `~/.wine-eloy`; it updates the
  prefix and can drop font registrations. Keep it on `~/.wine-bsa`.
- If a prefix upgrade breaks the Hub fonts, run `./fix-eloy-fonts.sh` against
  `~/.wine-eloy`, or rebuild the prefix.
