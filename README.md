# JUCE + BSA Windows plugins on Wine

Provision and repair Wine prefixes for **JUCE 8/9 Windows VST3 plugins** that
show a white/blank window, crash on open, or stop responding to clicks under
Wine + [yabridge](https://github.com/robbert-vdh/yabridge).

This repo also carries the verified fix for **Black Salt Audio Hub** and its
**Mix Bus / Clipper / CR-1** plugin GUIs and installers.

## Start here

| I want to… | Read |
| --- | --- |
| Set up an **Arch** PC (the verified setup) | **[ARCH.md](ARCH.md)** |
| Set up a **Fedora 44/45** PC in one command | **[FEDORA.md](FEDORA.md)** |
| Replicate on another PC using **my own Hub installer** | **[FROM-SCRATCH.md](FROM-SCRATCH.md)** |
| Fix **BSA plugins** already installed here | **[WINE-D2D.md](WINE-D2D.md)**, then `./setup-bsa-prefix.sh` |
| Fix the **BSA Hub white window** | **[HUB.md](HUB.md)** |
| Fix a **BSA/JUCE installer** that crashes (`-1073741819`) | **[BSA-INSTALLERS.md](BSA-INSTALLERS.md)** |
| Set up **Eloy Drums** (JUCE 9, separate prefix) | **[ELOY.md](ELOY.md)** |
| Fix a **generic JUCE plugin** (Zenbox, Temperance, Blackhole…) | **[HOW-IT-WORKS.md](HOW-IT-WORKS.md)** |
| Put a **Wine tray icon in a Wayland bar** | **[TRAY.md](TRAY.md)** |
| See proof it works | **[docs/SCREENSHOTS.md](docs/SCREENSHOTS.md)** |

## Working examples

| BSA Hub | BSA Mix Bus |
| --- | --- |
| <img src="docs/screenshots/hub.png" width="260"> | <img src="docs/screenshots/mix-bus.png" width="420"> |
| **CR-1** | **BSA Clipper** |
| <img src="docs/screenshots/cr-1.png" width="220"> | <img src="docs/screenshots/clipper.png" width="420"> |

More, including Zenbox and a fresh-prefix sign-in test:
**[docs/SCREENSHOTS.md](docs/SCREENSHOTS.md)**.

## Documentation map

| File | What it covers | Read when |
| --- | --- | --- |
| **[ARCH.md](ARCH.md)** | Arch packages, verified versions, `.wine-eloy`/`.wine-bsa` layout, one-command install | This machine or another Arch PC |
| **[FEDORA.md](FEDORA.md)** | Portable bundle, Fedora 44/45 install, USB/private GitHub download, troubleshooting | Moving to another PC |
| **[FROM-SCRATCH.md](FROM-SCRATCH.md)** | Rebuilding the Hub from your own official BSA installer | Someone else wants to replicate |
| **[WINE-D2D.md](WINE-D2D.md)** | Why BSA needs the d2d1/dcomp-patched Wine, `.wine-bsa` layout, verification | Mix Bus glitches or Clipper/CR-1 won't open |
| **[BSA-INSTALLERS.md](BSA-INSTALLERS.md)** | Patching JUCE 8.0.0 installers that crash with `-1073741819` | Silencer/Low Control/Instinct installs fail |
| **[HUB.md](HUB.md)** | Why the Hub is white, repacking Avalonia, signing the install helper, rebuild/run | Hub blank, or Hub installs fail |
| **[INSTALLERS.md](INSTALLERS.md)** | Running Windows plugin installers under Wine, click steps, known failures | An installer is blank or crashes |
| **[HOW-IT-WORKS.md](HOW-IT-WORKS.md)** | Plain-English explanation of DXVK, composition swap chains, browser redirects, focus, per-plugin software patch | You want to understand the fixes |
| **[ELOY.md](ELOY.md)** | Eloy Drums prefix, DXVK 2.7.1, content/license, verification | Setting up Eloy on Fedora/Arch |
| **[TRAY.md](TRAY.md)** | XEmbed → StatusNotifierItem bridge for Wine tray icons | Tray icon floats instead of sitting in the bar |
| **[docs/SCREENSHOTS.md](docs/SCREENSHOTS.md)** | Gallery with captions | Checking expected results |

## Script map

| Script | What it does | Typical command |
| --- | --- | --- |
| `install-bsa-arch.sh` | One-command Arch setup from the portable bundle | `./install-bsa-arch.sh --tray` |
| `install-bsa-fedora.sh` | One-command Fedora setup from the portable bundle | `./install-bsa-fedora.sh --tray` |
| `install-wine-d2d.sh` | Installs the d2d1/dcomp-patched Wine + WINELOADER router | `./install-wine-d2d.sh` |
| `setup-bsa-prefix.sh` | Copies BSA plugins/licenses/Hub from `.wine-eloy` into `.wine-bsa` | `./setup-bsa-prefix.sh` |
| `build-hub-unpacked.sh` | Extracts, patches, installs, and signs the repacked Hub | `./build-hub-unpacked.sh` |
| `sign-hub.sh` | Creates/reuses the `Moonbase LLC` cert and signs the Hub apphost | `./sign-hub.sh /path/BlackSaltAudioHub.exe` |
| `run-bsa-hub.sh` | Launches the Hub in `.wine-bsa` under patched Wine | `./run-bsa-hub.sh` |
| `wine-prefix-router` | yabridge `WINELOADER` shim: `.wine-bsa` → patched, others → system | installed by the scripts |
| `install-browser-handler.sh` | Routes Wine http(s) URLs to the Linux browser | `PREFIX=~/.wine-bsa ./install-browser-handler.sh` |
| `install-eloy-fedora.sh` | Creates `.wine-eloy`, installs DXVK 2.7.1 + VC runtime | `./install-eloy-fedora.sh` |
| `bsa-auto-install.sh` | Watches Hub downloads, patches JUCE installers, runs headless | `./bsa-auto-install.sh` |
| `bsa-sync.sh` | Adds the BSA prefix and runs `yabridgectl sync` | `bsa-sync` |
| `make-bundle.sh` | Builds `juce-wine-bundle.tar.zst` for another PC | `./make-bundle.sh` |
| `fix-eloy-fonts.sh` | Restores font registrations after a Wine version switch | `./fix-eloy-fonts.sh` |
| `patch-juce-software.py` | Switches a JUCE 8.0.x plugin from D2D to the software renderer | `./patch-juce-software.py Plugin.vst3 --apply` |
| `setup-juce-wine-plugins.sh` | Generic prefix repair: DXVK, browser, focus, yabridge, REAPER | `./setup-juce-wine-plugins.sh --prefix ~/.wine --reaper` |
| `run-wine-installer.sh` | Launches a Windows installer with the DXVK fix | `./run-wine-installer.sh Installer.exe` |

## Prefix layout

| Prefix | Wine | Contents |
| --- | --- | --- |
| `~/.wine-bsa` | patched d2d1/dcomp Wine (11.0) | BSA Hub, Mix Bus, Clipper, CR-1, licenses |
| `~/.wine-eloy` | system Wine (11.23) | Eloy, Zenbox, Drumforge, and the original Hub install used as the repack source |
| other prefixes | system Wine | anything else |

`wine-prefix-router` decides by `WINEPREFIX`, so yabridge can run both at once.
The Hub lives in `.wine-bsa` because its install helper must launch JUCE
installers under the same patched Wine.

## Quick commands

### Arch / Fedora / another PC

```bash
./make-bundle.sh
# copy juce-wine-bundle.tar.zst to the target, then:
mkdir -p ~/juce-wine-bundle
tar -xf juce-wine-bundle.tar.zst -C ~/juce-wine-bundle
cd ~/juce-wine-bundle
./install-bsa-arch.sh --tray      # Arch
# or: ./install-bsa-fedora.sh --tray
```

### This machine, BSA already installed

```bash
./install-wine-d2d.sh
./setup-bsa-prefix.sh
./run-bsa-hub.sh
```

### Generic JUCE plugin repair

```bash
./setup-juce-wine-plugins.sh --prefix "$HOME/.wine" --reaper
./patch-juce-software.py "/path/to/Plugin.vst3" --apply
```

Run `./setup-juce-wine-plugins.sh --help` for all options.

## Key facts

- **DXVK 2.7.1 is pinned deliberately.** 3.x can GPU-hang BSA; 2.6.1 renders but
  loses mouse input in JUCE 8.0.12 UIs.
- **BSA needs the patched Wine**, not the JUCE software patch. The software
  renderer makes BSA blank.
- **The Hub is Avalonia, not JUCE.** It needs a repack to software rendering and
  a signature that its install helper trusts.
- **The Hub helper is strict.** It only accepts a caller signed by a self-signed
  `Moonbase LLC` certificate, which `sign-hub.sh` creates locally.
- **Licensing is unchanged.** Plugins activate through the Hub and your BSA
  account; nothing here bypasses activation.

## Troubleshooting index

| Symptom | Go to |
| --- | --- |
| Hub is a white box | [HUB.md](HUB.md) |
| Hub says install failed / helper unreachable | [HUB.md](HUB.md), [WINE-D2D.md](WINE-D2D.md) |
| Installer says “encountered a serious problem” | [WINE-D2D.md](WINE-D2D.md) |
| Mix Bus glitches/closes; Clipper/CR-1 won't open | [WINE-D2D.md](WINE-D2D.md) |
| Plugin GUI blank/white, clicks dead | [HOW-IT-WORKS.md](HOW-IT-WORKS.md) |
| Activation link opens nothing | [HOW-IT-WORKS.md](HOW-IT-WORKS.md) |
| Wine icon floats on the desktop | [TRAY.md](TRAY.md) |
| Fedora package/install issue | [FEDORA.md](FEDORA.md) |

## Requirements

- Linux with Wine 11.x and working OpenGL/Vulkan drivers
- [yabridge](https://github.com/robbert-vdh/yabridge) 5.1.1 + `yabridgectl`
- `python3`, `curl`, `tar`, `zstd`; `java`/`openssl` only when rebuilding the Hub
- Fedora 44/45 packages and the prebuilt yabridge steps are in
  **[FEDORA.md](FEDORA.md)**

## Repository layout

```text
.
├── README.md                 ← this index
├── ARCH.md                   ← Arch packages and verified setup
├── FEDORA.md                 ← portable bundle on Fedora 44/45
├── FROM-SCRATCH.md           ← rebuild from your own Hub installer
├── WINE-D2D.md               ← patched-Wine prefix for BSA plugins
├── HUB.md                    ← repack/sign the BSA Hub
├── ELOY.md                   ← Eloy Drums on system Wine
├── BSA-INSTALLERS.md         ← fix crashing JUCE 8.0.0 installers
├── INSTALLERS.md             ← running Windows installers
├── HOW-IT-WORKS.md           ← technical explanation
├── TRAY.md                   ← XEmbed → SNI tray bridge
├── docs/
│   ├── SCREENSHOTS.md        ← gallery and captions
│   └── screenshots/          ← PNGs used above
├── install-bsa-arch.sh
├── install-bsa-fedora.sh
├── install-eloy-fedora.sh
├── install-wine-d2d.sh
├── setup-bsa-prefix.sh
├── build-hub-unpacked.sh
├── sign-hub.sh
├── run-bsa-hub.sh
├── wine-prefix-router
├── install-browser-handler.sh
├── bsa-auto-install.sh
├── bsa-sync.sh
├── make-bundle.sh
├── fix-eloy-fonts.sh
├── patch-juce-software.py
├── setup-juce-wine-plugins.sh
└── run-wine-installer.sh
```

## License

MIT
