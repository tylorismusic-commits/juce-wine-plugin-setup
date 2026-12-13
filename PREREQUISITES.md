# Prerequisites (start here)

This page explains **what Wine, yabridge, and winetricks are**, what each Wine
prefix needs, and how to check a new machine. You do not need to understand all
of it to use the wizard, but this is the map when something is missing.

## The three moving parts

| Tool | What it does | Why you need it |
| --- | --- | --- |
| **Wine** | Runs the Windows plugin and installer | Every prefix is a separate Windows-like environment |
| **yabridge** | Bridges a Windows VST/VST3 into a Linux DAW | REAPER/Ardour/Bitwig cannot load a `.vst3` directly |
| **winetricks** | Installs small Windows runtime pieces into a prefix | Fonts, VC++ runtimes, .NET, DXVK; only install what the app needs |

`winetricks` is **not** a plugin manager and it is **not** global. Each prefix
has its own `winetricks.log`. Installing `corefonts` in `~/.wine` does nothing
for `~/.wine-slate`.

## Host packages

These are the Linux-side packages. The wizard installs them for you when it can;
the doctor shows what is missing.

### Arch

```bash
sudo pacman -S wine-staging winetricks cabextract p7zip curl tar xz zstd \
  python python-xlib python-dbus python-gobject openssl xdg-utils \
  fontconfig desktop-file-utils
```

Install yabridge from the AUR or a repo package (`yabridge`,
`yabridgectl`). For Kontakt 8 use the Wine-10 build
(`yabridge-wine10-git yabridgectl-wine10-git`).

### Fedora

```bash
sudo dnf install wine winetricks cabextract p7zip curl tar xz zstd \
  python3 python3-xlib python3-dbus python3-gobject openssl xdg-utils \
  fontconfig desktop-file-utils
```

Fedora's `wine` package may be older than Wine 10. If a plugin needs a newer
Wine, use the WineHQ/COPR build. For Kontakt 8, the supported path is:

```bash
sudo dnf copr enable selimbucher/ni-wine
sudo dnf install ni-wine
# yabridge Wine 10 build:
sudo dnf copr enable ycollet/audinux
sudo dnf install yabridge
```

### Ubuntu / Debian

```bash
sudo dpkg --add-architecture i386
sudo apt update
sudo apt install wine winetricks cabextract p7zip-full curl tar xz-utils \
  zstd python3 python3-xlib python3-dbus python3-gi openssl xdg-utils \
  fontconfig desktop-file-utils
```

Use WineHQ packages if the distro Wine is older than 10. See
[DEBIAN-UBUNTU.md](DEBIAN-UBUNTU.md).

### BSA Hub repack

The Hub itself ships as a .NET single-file app. Turning it into a usable Wine
app needs:

- .NET **10 SDK** (the wizard can install it to `~/.dotnet-sdk`)
- Java runtime (for `sign-hub.sh`)
- network access for the first `sfextract`/`jsign` download

The plugins only need the finished Hub; the SDK is not a runtime dependency.

### Waves PowerShell shim

Waves Central checks PowerShell at startup. Wine's PowerShell 7 does not work
reliably here, so `install-waves.sh` builds a tiny .NET 10 shim. That is the only
reason .NET is needed for Waves; the plugins themselves do not use it.

### Also needed

- A working OpenGL/Vulkan driver (NVIDIA/AMD/Intel).
- A working audio stack (PipeWire/JACK/ALSA).
- `yabridgectl` on `PATH`.
- Enough disk: prefixes are commonly 2–15 GB each.

## Prefix matrix

Keep one Wine build per prefix. Never point the patched Wine at `~/.wine`.

| Prefix | Wine | What lives there | Required / recommended |
| --- | --- | --- | --- |
| `~/.wine` | system Wine 10/11 | Cradle/GGD, Soundtoys, misc plugins | `corefonts`, `vcrun2022`; `dotnet48` only if an app asks; optional DXVK |
| `~/.wine-slate` | patched d2d1/dcomp | Slate/JST, UAD/UA Connect, Eventide, Eiosis | PACE **5.10.5**, WebView2 runtime, VC++ 2015–2022; one iLok Cloud session |
| `~/.wine-bsa` | patched d2d1/dcomp | BSA Hub + BSA plugins only | VC++ runtime, fonts; repacking the Hub needs .NET 10 SDK + Java |
| `~/.wine-eloy` | system Wine + DXVK 2.7.1 | Eloy, AudioLoom, Drumforge, generic JUCE | `dxvk2071`, `vcrun2022`, fonts |
| `~/.wine-ni` | ni-wine | Native Access, Kontakt 8 | managed by `ni-wine`; `vcrun2022`/PowerShell from that stack |
| `~/.wine-waves` | system Wine | Waves Central / Waves plugins | PowerShell compatibility shim; .NET 10 SDK only to build it |

### Why `~/.wine` has so many winetricks packages

It was used as the general-purpose prefix: fonts, VC++ runtimes, .NET, media
codecs, browser pieces. That is normal for a catch-all prefix. The other
prefixes stay lean because their vendor installers bring what they need.

### Why the patched prefixes have no winetricks log

UA Connect, PACE, and the BSA Hub install their own VC++/.NET/Avalonia pieces.
Running broad `winetricks` verbs there can overwrite those files and break a
working prefix. Install only the specific missing component.

## The doctor

Run this first on any new machine:

```bash
curl -fsSL https://raw.githubusercontent.com/tylorismusic-commits/juce-wine-plugin-setup/main/check-prerequisites.sh \
  -o /tmp/check-prerequisites.sh
sh /tmp/check-prerequisites.sh
```

It prints:

- host commands and Wine version
- yabridge status
- every prefix, its winetricks log, and key components
- suggested fixes

To let it install missing host packages and safe runtime pieces:

```bash
sh /tmp/check-prerequisites.sh --fix
```

Or through the wizard:

```bash
sh /tmp/juce-wine-setup.sh --type check
```

The wizard's **studio** path runs the doctor first and marks app components
that it is about to install.

## Minimum viable install

If you only want to make music today:

1. Install the host packages above.
2. Run `check-prerequisites.sh --fix`.
3. Run `juce-wine-setup.sh --type studio` with:
   - PACE `License Support Win64.exe`
   - UA Connect installer
4. Sign in to UA Connect and iLok, open one iLok Cloud session.
5. Run `juce-wine-setup.sh --type optimize`.
6. Open REAPER and rescan VST3.

That gives you UAD, Slate/JST-ready PACE, desktop launchers, the login warm-up,
and the faster grouped hosts.

## Manual path still works

The wizard is a convenience, not a requirement. If you prefer manual installs:

- install Wine/yabridge/winetricks yourself
- create the prefix
- run the vendor installer with that prefix
- register the VST3 folder with `yabridgectl add` + `yabridgectl sync`
- use `REAPER_BIN=/path/to/reaper ~/.local/bin/reaper` if REAPER is not in a
  standard location

On Fedora KDE there is often no REAPER package; the wrapper prefers a native
package when present and otherwise falls back to `/opt/REAPER`, `~/REAPER`, and
the other common manual locations.

## Common missing pieces

| Symptom | Likely missing |
| --- | --- |
| Plugin GUI is blank/white | renderer patch / DXVK / patched Wine |
| Plugin hangs before its window | PACE license or iLok Cloud session |
| Slate/JST suddenly unlicensed | iLok Cloud is Closed |
| UAD says License Missing | entitlement is not on the signed-in UA account |
| BSA installer exits `-1073741819` | installer patch / patched Wine |
| No plugins in REAPER | yabridge not synced or wrong VST3 path |
| Cradle/GGD sign-in never returns | `app.cradle://` handler missing |

See the matching document from [README.md](README.md).
