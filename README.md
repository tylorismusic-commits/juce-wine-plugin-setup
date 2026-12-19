# Windows JUCE plugins on Linux with Wine

A practical guide and scripts for running **JUCE 8/9 Windows VST3 plugins**
under Wine and [yabridge](https://github.com/robbert-vdh/yabridge) — for the
cases where the plugin GUI is blank/white, the editor crashes, mouse clicks stop
working, or a vendor installer dies before it starts.

It also contains the tested fixes for:

- **Black Salt Audio Hub** (Avalonia white window, broken installs)
- **BSA Mix Bus / Clipper / CR-1 / Silencer / Low Control / Telos** GUIs and
  installers
- **Eloy Drums** (JUCE 9, separate prefix)
- Wine tray icons on Wayland bars such as Noctalia/Waybar

> This project contains **scripts and documentation only**. It does not include
> vendor installers, content libraries, or licenses. Download those from the
> vendor with your own account.

## New here?

Start with **[START-HERE.md](START-HERE.md)**. It gives the short beginner path,
the commands to run, and links to the one page you need next. Each wizard path
does its own prefix, installer, yabridge and launcher setup; only vendor
sign-ins are manual and clearly marked **WAITING**.

Then:

1. **[PREREQUISITES.md](PREREQUISITES.md)** — what Wine, yabridge and winetricks
   are, and what each prefix needs.
2. `check-prerequisites.sh` — checks the machine and every prefix.
3. `juce-wine-setup.sh --type studio` — iLok/PACE then UAD/UA Connect.
4. **[docs/SCREENSHOTS.md](docs/SCREENSHOTS.md)** — what success looks like.

## Start here

| Situation | Read |
| --- | --- |
| **I am new to Linux audio** | **[START-HERE.md](START-HERE.md)** |
| **What do I need installed?** | **[PREREQUISITES.md](PREREQUISITES.md)** + `check-prerequisites.sh` |
| **How do I remove a vendor cleanly?** | **[UNINSTALL.md](UNINSTALL.md)** |
| **I installed it but it needs a different fix** | **[REPAIR.md](REPAIR.md)** + `--type repair` |
| **All documents, grouped** | **[docs/INDEX.md](docs/INDEX.md)** |
| **I want a guided installer that asks questions** | **[WIZARD.md](WIZARD.md)** — `curl` + run |
| **I want a producer-ready machine in one day** | **[STUDIO-SETUP.md](STUDIO-SETUP.md)** |
| **Plugins take 1–2 minutes to open** | **[OPTIMIZE.md](OPTIMIZE.md)** + `--type optimize` |
| **Kontakt 8 / Native Instruments** | **[KONTAKT.md](KONTAKT.md)** + `--type native` |
| **Cradle Hub / GGD browser sign-in** | **[CRADLE-GGD.md](CRADLE-GGD.md)** + `--type cradle` |
| **Waves Central / Waves plugins** | **[WAVES.md](WAVES.md)** + `--type waves` |
| Installing BSA Hub from the official installer | **[FROM-SCRATCH.md](FROM-SCRATCH.md)** + `--type bsa-hub` |
| Installing BSA plugins/Hub from scratch | **[FROM-SCRATCH.md](FROM-SCRATCH.md)** |
| Using a portable bundle someone built for you (Fedora 44/45) | **[FEDORA.md](FEDORA.md)** |
| Using a portable bundle on Arch | **[ARCH.md](ARCH.md)** |
| BSA plugin GUI is blank, glitchy, or crashes | **[WINE-D2D.md](WINE-D2D.md)** |
| BSA installer exits with `-1073741819` | **[BSA-INSTALLERS.md](BSA-INSTALLERS.md)** |
| BSA Hub is a white box or cannot install | **[HUB.md](HUB.md)** |
| A generic JUCE plugin is white/blank or loses clicks | **[HOW-IT-WORKS.md](HOW-IT-WORKS.md)** |
| Do I need the REAPER wrapper? | **[HOW-IT-WORKS.md](HOW-IT-WORKS.md)** (environment variables) |
| Setting up Eloy Drums | **[ELOY.md](ELOY.md)** |
| Wine tray icon floats instead of using the bar | **[TRAY.md](TRAY.md)** |
| Use **Ardour, Mixbus, Bitwig, Carla, or Waveform** | **[HOSTS.md](HOSTS.md)** |
| iLok/PACE plugin hangs (Slate, JST, Soundtoys) | **[PACE-ILOK.md](PACE-ILOK.md)** |
| Install/update **Slate Digital** or **Kilohearts** | **[SLATE.md](SLATE.md)** + `./slate-versions.sh` |
| Install **ML Sound Lab** (MLDrums, Amped Roots, Omni, Wavebreaker) | **[ML-SOUND-LAB.md](ML-SOUND-LAB.md)** |
| Install **UAD / UA Connect** plugins (in `~/.wine-slate`) | **[UAD.md](UAD.md)** + `--type uad` |
| Installer/deletes fail with "Operation not permitted" | `lsattr -d ...` (see PACE-ILOK.md) |
| See what a working setup looks like | **[docs/SCREENSHOTS.md](docs/SCREENSHOTS.md)** |

## Screenshots

![REAPER with UAD 1176, GGD One Kit Wonder and BSA Clipper](docs/screenshots/reaper-studio-stack.png)

REAPER 7.86 with **UADx 1176**, **GGD One Kit Wonder: The Downbeat**, and
**BSA Clipper** loaded through yabridge at the same time. More:
**[docs/SCREENSHOTS.md](docs/SCREENSHOTS.md)**.

| BSA Hub | BSA Mix Bus |
| --- | --- |
| <img src="docs/screenshots/hub.png" width="260"> | <img src="docs/screenshots/mix-bus.png" width="420"> |
| **CR-1** | **BSA Clipper** |
| <img src="docs/screenshots/cr-1.png" width="220"> | <img src="docs/screenshots/clipper.png" width="420"> |

More, including Silencer and a fresh-prefix sign-in test:
**[docs/SCREENSHOTS.md](docs/SCREENSHOTS.md)**.

## How the setup is organized

| Prefix | Wine | Purpose |
| --- | --- | --- |
| `~/.wine` | system Wine | Cradle/GGD, Soundtoys, misc plugins |
| `~/.wine-bsa` | patched d2d1/dcomp Wine | BSA Hub, BSA plugins, BSA installs |
| `~/.wine-slate` | patched d2d1/dcomp Wine | Slate/JST cloud, Eventide, UAD and other D2D plugins |
| `~/.wine-eloy` | system Wine + DXVK 2.7.1 | Eloy Drums and all other non-BSA plugins (name is historical) |
| `~/.wine-ni` | ni-wine | Native Access, Kontakt 8, NI libraries |
| `~/.wine-waves` | system Wine | Waves Central and Waves plugins |
| other prefixes | system Wine | anything else |

`wine-prefix-router` chooses the Wine build from the plugin's prefix, so BSA
plugins get the patched Wine and everything else gets system Wine. yabridge
automatically uses the prefix containing each VST3.

### Why is the prefix called `.wine-eloy`?

**Bogren Digital Eloy Drums was the first plugin installed in that prefix**, so
the name stuck. It is **not** Eloy-only: AudioLoom/Moonbase, Eventide,
Drumforge, and any other non-BSA JUCE plugin also live there.

The scripts keep the name so existing yabridge links, launchers, and licenses do
not break. If you want a different prefix, set `ELOY_PREFIX` when running the
Eloy helper or the wizard; `.wine-bsa` is separate and reserved for BSA.
`~/.wine-slate` is separate and runs the patched Wine for Slate/D2D plugins.


## Documentation map

| File | What it covers |
| --- | --- |
| **[START-HERE.md](START-HERE.md)** | Beginner path: prerequisites → doctor → wizard → REAPER |
| **[PREREQUISITES.md](PREREQUISITES.md)** | Wine/yabridge/winetricks explained per prefix |
| **[docs/INDEX.md](docs/INDEX.md)** | Every page grouped by task |
| **[WIZARD.md](WIZARD.md)** | One interactive script: checks the system, asks what you install, picks prefix/Wine/patch |
| **[STUDIO-SETUP.md](STUDIO-SETUP.md)** | Recommended one-day order: iLok, UAD, Slate, Kontakt, Cradle |
| **[KONTAKT.md](KONTAKT.md)** | Kontakt 8 / Native Access via ni-wine (`~/.wine-ni`) |
| **[CRADLE-GGD.md](CRADLE-GGD.md)** | Cradle Hub / GGD `app.cradle://` browser handler |
| **[WAVES.md](WAVES.md)** | Waves Central, PowerShell shim, device licenses, WaveShell/VST3 |
| **[UNINSTALL.md](UNINSTALL.md)** | Safe uninstall order, deactivation first, Waves example |
| **[REPAIR.md](REPAIR.md)** | Fix an installed plugin/prefix without reinstalling |
| **[OPTIMIZE.md](OPTIMIZE.md)** | Warming, yabridge groups, font slimming, REAPER cache cleanup |
| **[FROM-SCRATCH.md](FROM-SCRATCH.md)** | Build the patched setup using your own BSA Hub installer |
| **[FEDORA.md](FEDORA.md)** | Portable bundle and install steps on Fedora 44/45 |
| **[DEBIAN-UBUNTU.md](DEBIAN-UBUNTU.md)** | Ubuntu/Debian packages, Wine version notes, wizard usage |
| **[ARCH.md](ARCH.md)** | Arch packages, reference versions, manual setup |
| **[WINE-D2D.md](WINE-D2D.md)** | Why BSA needs the patched Wine, prefix layout, verification |
| **[BSA-INSTALLERS.md](BSA-INSTALLERS.md)** | Patch JUCE 8.0.0 installers that crash with `-1073741819` |
| **[HUB.md](HUB.md)** | Repack the Avalonia Hub, sign its install helper, rebuild |
| **[ELOY.md](ELOY.md)** | Eloy Drums prefix, DXVK, installer, content, license |
| **[INSTALLERS.md](INSTALLERS.md)** | Running ordinary Windows plugin installers |
| **[HOW-IT-WORKS.md](HOW-IT-WORKS.md)** | Plain-English explanation of DXVK, D2D, focus and the software patch |
| **[HOSTS.md](HOSTS.md)** | Using the plugins in Ardour/Bitwig/Carla/Mixbus and the required environment |
| **[PACE-ILOK.md](PACE-ILOK.md)** | current PACE License Support (5.10.5 tested), license DB repair, and why unlicensed plugins hang |
| **[SLATE.md](SLATE.md)** | Complete Access direct installers, current Slate/Kilohearts builds |
| **[ML-SOUND-LAB.md](ML-SOUND-LAB.md)** | Which ML Sound Lab plugins use `.wine` vs `.wine-slate` |
| **[UAD.md](UAD.md)** | UA Connect/PACE setup and the component capture/extract fix |
| **[TRAY.md](TRAY.md)** | XEmbed → StatusNotifierItem bridge for Wine tray icons |
| **[docs/SCREENSHOTS.md](docs/SCREENSHOTS.md)** | Screenshot gallery with captions |

## Script map

| Script | What it does |
| --- | --- |
| `check-prerequisites.sh` | Doctor: host packages, yabridge, and every prefix's Wine/winetricks/components |
| `juce-wine-setup.sh` | Guided installer for check, studio, iLok, UAD, BSA, AudioLoom, Eventide, Drumforge, Eloy, generic JUCE |
| `install-bsa-arch.sh` | One-command BSA setup on Arch from a portable bundle |
| `install-bsa-fedora.sh` | One-command BSA setup on Fedora from a portable bundle |
| `install-eloy-fedora.sh` | Creates the Eloy prefix, installs DXVK, optionally runs the MSI |
| `install-wine-d2d.sh` | Installs the d2d1/dcomp-patched Wine and the router |
| `setup-bsa-prefix.sh` | Moves/copies BSA plugins and licenses from an older prefix |
| `build-hub-unpacked.sh` | Extracts, patches, installs, and signs the repacked Hub |
| `sign-hub.sh` | Creates the local `Moonbase LLC` signing certificate |
| `run-bsa-hub.sh` | Launches the Hub in `~/.wine-bsa` |
| `setup-daw-compat.sh` | Writes non-DXVK session env, installs the prefix-aware wine wrapper and launchers for Ardour/Carla/Bitwig/Mixbus/Waveform |
| `check-ilok.sh` | Diagnoses iLok/PACE plugins; uses the patched Wine for `.wine-slate`/`.wine-bsa` |
| `slate-versions.sh` | Lists current Slate/Kilohearts builds and direct-download links |
| `slate-cpu-render.sh` | Forces Slate plugins with the setting to CPU rendering (fixes Infinity EQ 2) |
| `uad-capture.sh` | Captures UA Connect component `.tgz` downloads before Wine extraction fails |
| `uad-install-captured.sh` | Extracts captured UAD VST3/component bundles into the prefix |
| `uad-watch-install.sh` | Watches UA Connect downloads and installs UAD components automatically (defaults to `.wine-slate`) |
| `catalog-plugins.py` | Builds `~/PLUGIN-CATALOG.md` + CSV from `yabridgectl status` |
| `test-plugins.py` | Headless carla load test for cataloged plugins (Xvfb) |
| `bsa-auto-install.sh` | Watches Hub downloads, patches queued JUCE installers, and handles multiple products |
| `bsa-sync.sh` | Registers the BSA prefix and runs `yabridgectl sync` |
| `wine-prefix-router` | yabridge `WINELOADER` shim, routes by prefix |
| `install-browser-handler.sh` | Sends Wine http(s) URLs to the Linux browser |
| `install-cradle-handler.sh` | Registers `app.cradle://` / `cradle://` so Cradle Hub and GGD sign-in returns from the browser |
| `patch-wine-sni-bridge.py` | Hides the floating Wine tray host and fixes Noctalia/HiDPI tray menus |
| `install-desktop-entries.sh` | Prefix-aware iLok, UA Connect, BSA Hub, Cradle and Waves launchers; removes duplicates |
| `install-waves.sh` | Waves Central in `~/.wine-waves`, PowerShell shim, launcher, yabridge |
| `install-waves-powershell-shim.sh` | Reports PowerShell 5.1 to Waves Central under Wine |
| `uninstall-waves.sh` | Deactivate Waves, then remove prefix/links/launchers/cache |
| `wine-plugin-warmup.sh` | Starts Wine/PACE/UA Helper and page-caches WebView2/plugin files at login |
| `install-wine-warmup.sh` | Installs the warm-up script and systemd user service |
| `install-yabridge-groups.sh` | Groups UAD/BSA/Canvas plugins into shared Wine hosts |
| `slim-wine-fonts.sh` | Moves large unused CJK fonts out of a Wine prefix |
| `clean-reaper-plugin-cache.py` | Removes stale REAPER VST cache entries/empty company folders |
| `fix-eloy-fonts.sh` | Restores font registry entries after a prefix upgrade |
| `make-bundle.sh` | Builds a portable bundle for another machine |
| `patch-juce-software.py` | Switches a JUCE 8.0.x renderer to software/GDI |
| `setup-juce-wine-plugins.sh` | Generic JUCE prefix repair: DXVK, browser, focus, yabridge, REAPER |
| `run-wine-installer.sh` | Launches a Windows installer with the DXVK fix |

Each script prints what it is doing. Run `./script.sh --help` where supported.

## Quick commands

**Guided (any supported plugin):**

```bash
curl -fsSL https://raw.githubusercontent.com/tylorismusic-commits/juce-wine-plugin-setup/main/juce-wine-setup.sh \
  -o /tmp/juce-wine-setup.sh
sh /tmp/juce-wine-setup.sh
```

**First-time studio (iLok → UAD):**

```bash
sh /tmp/juce-wine-setup.sh --type studio \
  --installer "/path/to/UA_Connect.exe" \
  --license-installer "/path/to/License Support Win64.exe"
```

**Kontakt 8 / NI:**

```bash
sh /tmp/juce-wine-setup.sh --type native
```

**Cradle Hub / GGD callback:**

```bash
sh /tmp/juce-wine-setup.sh --type cradle
```

**Faster plugin loading + clean REAPER list:**

```bash
sh /tmp/juce-wine-setup.sh --type optimize
```

**Repair desktop launchers:**

```bash
sh /tmp/juce-wine-setup.sh --type desktop
```

**BSA on Fedora/Arch from a bundle:**

```bash
mkdir -p ~/juce-wine-bundle
tar -xf juce-wine-bundle.tar.zst -C ~/juce-wine-bundle
cd ~/juce-wine-bundle
./install-bsa-fedora.sh --tray     # Fedora
# or: ./install-bsa-arch.sh --tray  # Arch
```

Then launch the Hub, sign in, install products, and run `bsa-sync`.

**Generic JUCE plugin on an existing prefix:**

```bash
./setup-juce-wine-plugins.sh --prefix "$HOME/.wine" --reaper
./patch-juce-software.py "/path/to/Plugin.vst3" --apply
```

**Eloy Drums on Fedora:**

```bash
./install-eloy-fedora.sh --msi "/path/to/Eloy Drums 1.2.1 Windows.msi"
```

## If something goes wrong

Start with the log for the part that failed:

```bash
# Hub / Hub-driven installs
tail -80 ~/.wine-bsa/drive_c/users/*/AppData/Local/Black Salt Audio/Hub/logs/*.log

# yabridge / plugin loading (launch REAPER from a terminal)
YABRIDGE_DEBUG_LEVEL=2 ~/.local/bin/reaper > ~/reaper.log 2>&1
grep -E "wine prefix|wine version|stack overflow|Unhandled|dcomp|d2d" ~/reaper.log | tail -60

# Confirm which Wine a plugin uses
readlink ~/.vst3/yabridge/PluginName.vst3/Contents/x86_64-win/PluginName.vst3
```

If the wizard itself fails, it writes a support report automatically:

```text
~/.local/state/juce-wine-setup/reports/report-YYYYMMDD-HHMMSS.txt
```

Attach that file when asking for help. It contains versions, prefixes, services
and recent logs, but no passwords or license data. Installer prompts accept the
current vendor build; the wizard does not pin installer versions.

## Requirements

| Need | Why |
| --- | --- |
| Linux + OpenGL/Vulkan driver | plugin GUIs and DXVK |
| Wine 10/11 | runs the Windows plugins |
| yabridge + `yabridgectl` | bridges VST/VST3 into REAPER |
| winetricks | per-prefix fonts/VC++/.NET/DXVK |
| Python 3, curl, tar, zstd, cabextract, 7z | helpers and installers |
| .NET 10 SDK + Java | .NET for the BSA Hub repack and Waves shim; Java for Hub signing |

Full per-prefix explanation and Fedora/Arch/Ubuntu package commands:
**[PREREQUISITES.md](PREREQUISITES.md)**.

Run the doctor first:

```bash
./check-prerequisites.sh
```

Java/OpenSSL only when rebuilding the BSA Hub.

## Repository layout

```text
.
├── README.md                  ← index
├── START-HERE.md              ← read this first
├── PREREQUISITES.md           ← host + per-prefix requirements
├── STUDIO-SETUP.md            ← recommended one-day order
├── WIZARD.md                  ← menu, flags, examples
├── docs/
│   ├── INDEX.md               ← all docs by task
│   ├── SCREENSHOTS.md
│   └── screenshots/
├── UAD.md  PACE-ILOK.md  SLATE.md  KONTAKT.md
├── CRADLE-GGD.md  ELOY.md  ML-SOUND-LAB.md
├── WAVES.md  UNINSTALL.md  REPAIR.md  OPTIMIZE.md  TRAY.md
├── FROM-SCRATCH.md  FEDORA.md  DEBIAN-UBUNTU.md  ARCH.md
├── WINE-D2D.md  BSA-INSTALLERS.md  HUB.md
├── INSTALLERS.md  HOW-IT-WORKS.md  HOSTS.md
├── check-prerequisites.sh         ← doctor
├── juce-wine-setup.sh             ← wizard
├── install-desktop-entries.sh
├── install-waves.sh  install-waves-powershell-shim.sh
├── uninstall-waves.sh
├── install-wine-d2d.sh
├── install-bsa-*.sh  bsa-*.sh
├── uad-*.sh
├── install-wine-warmup.sh  wine-plugin-warmup.sh
├── install-yabridge-groups.sh  slim-wine-fonts.sh
├── clean-reaper-plugin-cache.py
├── wine-prefix-router
└── setup-*.sh  build-hub-unpacked.sh  sign-hub.sh
```

## Legal

MIT for the scripts and docs. Vendor software, installers, content, and
licenses remain under their own terms. Do not publish bundles that contain
vendor binaries; build them locally and keep them private.
