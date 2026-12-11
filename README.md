# JUCE Wine Plugin Setup

Provision or repair a Wine prefix for **JUCE 8/9 Windows VST3 plugins** whose GUIs show up as a **white/blank box**, crash, or stop responding to clicks under Wine, typically when loaded through [yabridge](https://github.com/robbert-vdh/yabridge).

> **New here?** Read [HOW-IT-WORKS.md](HOW-IT-WORKS.md) first — it explains the two fixes in plain English, with a copy-paste Blackhole example.

## Black Salt Audio Hub

The Hub is Avalonia/.NET, not JUCE. It ships as a single-file bundle and
defaults to ANGLE/DirectComposition, which Wine renders as a white box. Repack
it into a normal self-contained app with software rendering, install it into the
patched-Wine BSA prefix, and sign it for the install helper:

```bash
./build-hub-unpacked.sh
./run-bsa-hub.sh
```

The Hub then renders, signs in, installs products, and activates them. Details:
**[HUB.md](HUB.md)**.

## BSA plugin GUIs (Mix Bus / Clipper)

BSA's current plugins use JUCE 8 Direct2D + DirectComposition. On stock Wine,
Mix Bus glitches/closes and Clipper crashes before its window opens. The
software-renderer patch does not fix this.

Use the **d2d1/dcomp-patched Wine** in a separate `~/.wine-bsa` prefix, while
keeping the Hub and other plugins on system Wine in `~/.wine-eloy`:

```bash
./install-wine-d2d.sh
./setup-bsa-prefix.sh
```

`wine-prefix-router` routes yabridge hosts by prefix. Details:
**[WINE-D2D.md](WINE-D2D.md)**.

## Another computer (Fedora)

The Hub/plugin fixes are portable. Build a bundle on a working machine:

```bash
./make-bundle.sh
```

Copy `juce-wine-bundle.tar.zst` to the Fedora PC, then:

```bash
mkdir -p ~/juce-wine-bundle
tar -xf juce-wine-bundle.tar.zst -C ~/juce-wine-bundle
cd ~/juce-wine-bundle
./install-bsa-fedora.sh --tray
```

The installer sets up Fedora's Wine, prebuilt yabridge 5.1.1, the patched Wine,
`~/.wine-bsa`, the repacked signed Hub, the Wine browser redirect (for sign-in),
the REAPER wrapper, and the tray bridge. Then launch the
Hub, sign in through the browser, click Install for each BSA product, and run
`yabridgectl sync`.

Full walkthrough: **[FEDORA.md](FEDORA.md)**.
Replicating on another machine with your own Hub installer:
**[FROM-SCRATCH.md](FROM-SCRATCH.md)** (no BSA binaries are redistributed).


Requirements: Fedora with `sudo`, an internet connection, and your BSA
account. The prebuilt Hub means no .NET SDK, no Hub installer, and no source
build is needed on the target.

## Wine tray icons in the bar

Wine uses XEmbed; Wayland bars use StatusNotifierItem. Use the XEmbed → SNI
bridge so the Hub's tray icon appears in Noctalia/Waybar instead of a floating
Wine window. Details and a systemd user service: **[TRAY.md](TRAY.md)**.

## Running plugin installers

BSA/Black Salt installers are JUCE GUI apps. Launch them with the prefix's DXVK fix:

```bash
WINEPREFIX="$HOME/.wine-eloy" ./run-wine-installer.sh "/path/to/Installer.exe"
```

Full details, click steps and troubleshooting: **[INSTALLERS.md](INSTALLERS.md)**.

## Quick start: repair the primary prefix and patch Blackhole

```bash
cd ~
./setup-juce-wine-plugins.sh \
  --prefix "$HOME/.wine" \
  --reaper \
  --patch-plugin "$HOME/.wine/drive_c/Program Files/Common Files/VST3/Eventide/Blackhole.vst3/Contents/x86_64-win/Blackhole.vst3"
```

Drop `--reaper` if you don't use REAPER. This does the runtime fixes for the
whole prefix and applies the software-renderer patch to Blackhole only.



## Problems this fixes

### 1. White/blank GUI

JUCE 8+ uses Direct2D. On Windows it asks DXGI for a **composition swap chain**. Wine/DXVK may not implement it, so the editor window is created but never painted:

```
DxgiFactory::CreateSwapChainForComposition: Not implemented
```

Fix: set this in the **DAW's environment** (not just a `dxvk.conf` next to yabridge-host):

```
DXVK_CONFIG="dxgi.enableDummyCompositionSwapchain = True"
```

### 2. GPU hang / crash with some plugins

DXVK 3.x can GPU-hang and crash some Direct2D plugins (verified with **BSA Mix Bus**, JUCE 8.0.12):

```
DxvkSubmissionQueue: Timeout occured, GPU likely hung.
```

Fix: use **DXVK 2.7.1** (`winetricks dxvk2071`). DXVK 2.6.1 renders but loses mouse input in Moonbase/JUCE 8.0.12 windows; 2.7.1 restores it.

### 3. Activation links crash the DAW

Plugins using browser-based activation call `ShellExecuteW -> winebrowser -> <browser>`. By default winebrowser tries `xdg-open` and friends, but that path is fragile (and a shell script cannot be spawned directly by `__wine_unix_spawnvp`).

Fix: tell Wine explicitly which Linux command to use via the registry:

```bash
wine reg add "HKCU\Software\Wine\WineBrowser" /v Browsers /t REG_SZ \
  /d "/bin/sh /home/$USER/.local/share/juce-wine-tools/open-url" /f
```

`open-url` logs the URL to `~/.local/share/juce-wine-tools/urls.log` and opens it in the **Linux default browser**. For a Flatpak browser it uses `flatpak run <app> --new-tab`, otherwise `/usr/bin/xdg-open`. The `/bin/sh` prefix is required; winebrowser cannot exec a script directly. The script installs this automatically.

If the plugin shows a spinner, it is waiting for activation. Open the last logged URL manually and complete activation in the browser:

```bash
url=$(tail -1 ~/.local/share/juce-wine-tools/urls.log | awk '{print $2}')
flatpak run app.zen_browser.zen --new-tab "$url"   # or: xdg-open "$url"
```

Note: a plugin can still crash **before** calling the browser. BSA Mix Bus (JUCE 8.0.12) stack-overflows in its Moonbase activation code under Wine; the registry redirect is never reached. Activate BSA on Windows and copy its license directory, or use a Windows VM.

### 4. Clicks stop working after a plugin crash

A crashing Wine plugin can leave the compositor's `_NET_ACTIVE_WINDOW` stuck on a hidden 1x1 helper window. Worse, a full-screen override-redirect helper window can stack **above** the DAW and swallow every mouse click while the UI still looks normal.

Fix: run `fix-x-focus`. It unmaps the stale full-screen/1x1 override-redirect windows and resets X input focus:

```bash
fix-x-focus
```

(Installed by the script. Run it after a crash, or restart the DAW.)

### 5. Moonbase / AudioLoom plugin UIs (Canvas, BSA)

JUCE 8.0.12 hard-codes the Direct2D renderer. Under Wine that can render but
swallow mouse input (DXVK 2.7.1 fixes the input). Some UIs also glitch because
Wine's `PushLayer`/`PopLayer` are stubs.

For plugins that render correctly with JUCE's software renderer, `patch-juce-software.py`
redirects the D2D constructor to the GDI one (the same data-level change JUCE
8.0.13+ makes automatically under Wine). This fixes both input and D2D layer
glitches for those plugins:

```bash
./patch-juce-software.py "/path/to/Plugin.vst3" --apply
```

It keeps a `.orig` backup; `--revert` restores it. Verified with **Zenbox**, **Temperance Pro** and **Temperance Lite**. **ML Wavebreaker** renders correctly on DXVK 2.7.1 without the patch. BSA's UI needs D2D images, so the software patch makes it blank; leave BSA on DXVK 2.7.1 and expect minor layer artifacts.

## Requirements

- Linux (tested on Arch; written for Fedora as well)
- Wine (Wine 11.x tested)
- [yabridge](https://github.com/robbert-vdh/yabridge) + `yabridgectl`
- `winetricks`, `cabextract`, `p7zip`
- Python 3 + `python-xlib` (for `fix-x-focus`)

Fedora example:

```bash
sudo dnf install wine winetricks cabextract p7zip python3-xlib xdg-utils

# yabridge 5.1.1 prebuilt (works on Fedora 44/45):
mkdir -p ~/.local/share ~/.local/bin
curl -sSL https://github.com/robbert-vdh/yabridge/releases/download/5.1.1/yabridge-5.1.1.tar.gz \
  | tar -xz -C ~/.local/share
ln -sf ~/.local/share/yabridge/yabridgectl ~/.local/bin/yabridgectl
export PATH="$HOME/.local/bin:$PATH"
```

## Usage

```bash
chmod +x setup-juce-wine-plugins.sh

# Retrofit an existing prefix, add a REAPER launcher
./setup-juce-wine-plugins.sh --prefix ~/.wine --reaper

# Create a fresh dedicated prefix
./setup-juce-wine-plugins.sh --prefix ~/.wine-plugins --create --reaper

# Also install an MSI and patch plugins that need the software renderer
./setup-juce-wine-plugins.sh --prefix ~/.wine-plugins --create --reaper \
  --install-msi "/path/to/Eloy Drums 1.2.1 Windows.msi" \
  --patch-plugin "/path/to/Zenbox.vst3/Contents/x86_64-win/Zenbox.vst3" \
  --patch-plugin "/path/to/Temperance Pro.vst3/Contents/x86_64-win/Temperance Pro.vst3"

# Show what would happen without changing anything
./setup-juce-wine-plugins.sh --prefix ~/.wine --dry-run
```

After running, **restart the DAW**. Then rescan VST3 plugins; yabridge plugins live in `~/.vst3/yabridge`.

Run `./setup-juce-wine-plugins.sh --help` for all options.

### Options

| Option | Description |
| --- | --- |
| `--prefix PATH` | Wine prefix to create or repair (required) |
| `--create` | Create the prefix if it does not exist (win64) |
| `--install-msi FILE` | Install an MSI into the prefix |
| `--plugin-dir DIR` | VST3 directory to register instead of the prefix default |
| `--no-dxvk` | Skip the DXVK install |
| `--dxvk-verb VERB` | winetricks DXVK verb (default `dxvk2071`; use `dxvk` for latest) |
| `--patch-plugin FILE` | Apply the software-renderer patch to a JUCE 8.0.x plugin binary (repeatable) |
| `--fonts` | Also install core fonts |
| `--no-yabridge` | Do not add/sync with `yabridgectl` |
| `--no-global-env` | Do not write `~/.config/environment.d/90-juce-wine.conf` |
| `--no-browser-shim` | Do not install the detached `xdg-open` shim |
| `--reaper` | Create `~/.local/bin/reaper` + desktop entry with all fixes |
| `--reaper-bin PATH` | REAPER binary for `--reaper` (default `/usr/lib/REAPER/reaper`) |
| `--dry-run` | Print actions without changing anything |

## What it changes

- Creates a win64 prefix (only with `--create`) and sets Windows 10 mode.
- Installs DXVK **2.7.1** and `vcrun2022` via winetricks.
- Writes `DXVK_CONFIG` to `~/.config/environment.d/90-juce-wine.conf`.
- Installs `~/.local/bin/fix-x-focus`.
- Installs `~/.local/bin/xdg-open` (fallback shim) and sets WineBrowser\Browsers to a `/bin/sh` URL logger that opens the Linux default browser.
- With `--reaper`, writes:
  - `~/.local/bin/reaper` (exports the fix, resets focus, then execs REAPER)
  - `~/.local/share/applications/cockos-reaper.desktop`
- Adds the prefix's VST3 directory to `yabridgectl` and runs `yabridgectl sync`.
- With `--patch-plugin`, applies the software-renderer patch to the listed plugin binaries (with `.orig` backups).

## Notes and caveats

- **DXVK 2.7.1 is pinned deliberately.** DXVK 3.2.1 causes GPU hangs with BSA Mix Bus; DXVK 2.6.1 renders but loses mouse input in Moonbase/JUCE 8.0.12 UIs. Remove the pin with `--dxvk-verb dxvk` only if you do not need those plugins.
- **JUCE versions differ.** Eloy Drums (JUCE 9.0.1) renders without the override; Zenbox (8.0.12), Drumforge (8.0.8) and BSA Mix Bus (8.0.12) need it.
- **Wine 10/11 + yabridge 5.1.1 release builds** can be unstable. If `yabridgectl sync` fails, use a yabridge development build or Wine 9.21.
- Some plugins still hit incomplete Wine Direct2D paths. Example: Drumforge **DF-Q 2** crashes with `d2d_device_context_DrawImage: Unhandled image`; that is a Wine limitation, not a prefix/config issue.
- This only configures the runtime. Plugin installers, licenses, and content downloads remain your responsibility.

## License

MIT
