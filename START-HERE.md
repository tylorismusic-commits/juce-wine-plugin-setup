# Start here (beginner path)

New to Linux audio, or setting up a fresh studio machine? Follow this page.
It keeps the commands short and sends you to the detailed page only when needed.

## What this project is

Scripts and documentation that make **Windows music plugins** run in **REAPER**
(or Ardour/Bitwig/Carla) on Linux using Wine and yabridge.

It does **not** contain plugin installers, samples, content, or licenses. You
download those from the vendor with your own account.

## 1. Install the Linux basics

You need Wine, yabridge, winetricks, and a few tools. Pick your distro:

```bash
# Arch
sudo pacman -S wine-staging winetricks cabextract p7zip curl tar xz zstd \
  python python-xlib python-dbus python-gobject openssl xdg-utils \
  fontconfig desktop-file-utils

# Fedora
sudo dnf install wine winetricks cabextract p7zip curl tar xz zstd \
  python3 python3-xlib python3-dbus python3-gobject openssl xdg-utils \
  fontconfig desktop-file-utils

# Ubuntu / Debian
sudo dpkg --add-architecture i386
sudo apt update
sudo apt install wine winetricks cabextract p7zip-full curl tar xz-utils \
  zstd python3 python3-xlib python3-dbus python3-gi openssl xdg-utils \
  fontconfig desktop-file-utils
```

Install yabridge/yabridgectl from your distro or let the wizard download a
prebuilt copy. Full details and Fedora/Kontakt notes:
**[PREREQUISITES.md](PREREQUISITES.md)**.

## 2. Check the machine

```bash
curl -fsSL https://raw.githubusercontent.com/tylorismusic-commits/juce-wine-plugin-setup/main/check-prerequisites.sh \
  -o /tmp/check-prerequisites.sh
sh /tmp/check-prerequisites.sh
```

It prints a pass/warn table for the host and for every Wine prefix. If it says
packages are missing:

```bash
sh /tmp/check-prerequisites.sh --fix
```

## 3. Run the wizard

```bash
curl -fsSL https://raw.githubusercontent.com/tylorismusic-commits/juce-wine-plugin-setup/main/juce-wine-setup.sh \
  -o /tmp/juce-wine-setup.sh
sh /tmp/juce-wine-setup.sh
```

For a first studio machine choose:

```text
1) Studio setup: iLok/PACE, then UAD/UA Connect
```

It will ask for the location of two vendor installers:

- **PACE License Support**
- **UA Connect**

Use whatever current installer you downloaded; the wizard does not require a
specific version or filename. You can point it at the `.exe` or at a folder and
choose from the list. Both come from the vendor. The wizard installs them into
`~/.wine-slate`, starts PACE, installs desktop launchers, and sets up the login
warm-up.

If the PACE installer exits with code 67 or does not create iLok License
Manager, use the tested **PACE 5.10.5** `License Support Win64.exe` instead of
the newest package. See
[PACE-ILOK.md](PACE-ILOK.md#known-failure-latest-installer-exits-67-on-fedora-44).

Then, in iLok License Manager:

1. Sign in with the account that owns your licenses.
2. Let **Operation in progress** finish.
3. Open **one** iLok Cloud session.

In UA Connect:

1. Sign in.
2. Click **Download / Download All** for licensed UAD plugins.
3. Leave the wizard's watcher running; it installs the components.

## 4. Open REAPER

Use the REAPER menu entry or:

```bash
reaper
```

Rescan VST3. You should see your plugins under the vendors in the FX browser.

![REAPER with UAD 1176, GGD One Kit Wonder and BSA Clipper](docs/screenshots/reaper-studio-stack.png)

REAPER 7.86 with UADx 1176, GGD One Kit Wonder and BSA Clipper loaded through
yabridge. The mixer tracks show each plugin on its own track.

More screenshots: **[docs/SCREENSHOTS.md](docs/SCREENSHOTS.md)**.

## 5. Make it faster

```bash
sh /tmp/juce-wine-setup.sh --type optimize
```

This starts Wine/PACE at login, groups heavy plugins into shared hosts, cleans
large unused fonts, and removes stale REAPER company entries.

## Pick your next step

| You want… | Run / read |
| --- | --- |
| Everything, in the right order | **[STUDIO-SETUP.md](STUDIO-SETUP.md)** |
| Only iLok/PACE | `juce-wine-setup.sh --type ilok` + **[PACE-ILOK.md](PACE-ILOK.md)** |
| UAD / UA Connect | `juce-wine-setup.sh --type uad` + **[UAD.md](UAD.md)** |
| Slate / JST | **[SLATE.md](SLATE.md)** |
| Kontakt 8 / Native Instruments | `juce-wine-setup.sh --type native` + **[KONTAKT.md](KONTAKT.md)** |
| Cradle / GGD | `juce-wine-setup.sh --type cradle` + **[CRADLE-GGD.md](CRADLE-GGD.md)** |
| Waves Central / Waves plugins | `juce-wine-setup.sh --type waves` + **[WAVES.md](WAVES.md)** |
| BSA Hub from the official installer | `juce-wine-setup.sh --type bsa-hub` + **[FROM-SCRATCH.md](FROM-SCRATCH.md)** |
| BSA plugins | `juce-wine-setup.sh --type bsa` + **[FROM-SCRATCH.md](FROM-SCRATCH.md)** |
| Eloy Drums | `juce-wine-setup.sh --type eloy` + **[ELOY.md](ELOY.md)** |
| Fix a broken GUI | **[HOW-IT-WORKS.md](HOW-IT-WORKS.md)** / **[WINE-D2D.md](WINE-D2D.md)** |
| Fix a license hang | **[PACE-ILOK.md](PACE-ILOK.md)** |
| Fix the tray icon | **[TRAY.md](TRAY.md)** |
| Remove a vendor cleanly | **[UNINSTALL.md](UNINSTALL.md)** |
| I installed it but need a different fix | **[REPAIR.md](REPAIR.md)** + `--type repair` |
| See every document | **[README.md](README.md#documentation-map)** |

## Adding more plugins later

You do **not** need to rerun the wizard. Open the vendor launcher:

| Vendor | What happens |
| --- | --- |
| UAD / UA Connect | The launcher starts `uad-watch-install.sh` for `~/.wine-slate` automatically |
| BSA | The Hub launcher starts the multi-product patched-installer watcher, then runs `bsa-sync` when the Hub closes |
| Waves | The Waves Central launcher refreshes yabridge when it closes |
| Slate/JST | Install through Complete Access; keep `~/.wine-slate` and the iLok Cloud session |

After installing, reopen/rescan REAPER. That’s it.

## If something breaks

The wizard writes a support report automatically:

```text
~/.local/state/juce-wine-setup/reports/report-YYYYMMDD-HHMMSS.txt
```

It includes the distro, Wine/yabridge versions, prefixes, services, and recent
logs. Attach that file when asking for help. It does not include passwords or
license data.

## If you only remember three things

1. **One prefix per vendor line.** Don't mix BSA/Slate/UAD into `~/.wine`.
2. **One iLok Cloud session per machine.** Put cloud plugins in `~/.wine-slate`.
3. **Run `check-prerequisites.sh` first.** It tells you what is actually
   missing instead of guessing.
