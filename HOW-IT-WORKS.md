# How it works (plain English)

There are **two independent fixes** in this repo. You usually want both:

1. **Runtime fixes** — make Wine able to draw and interact with JUCE 8 plugin windows.
   These apply to every plugin in the prefix.
2. **A per-plugin patch** — for plugins that still glitch or ignore clicks, switch
   that one plugin from the Direct2D painter to JUCE's software painter.

Neither fix touches audio. They only affect the editor window.

---

## Part 1 — The runtime fixes

### The white box

Think of the plugin's editor as a picture being painted onto a canvas. JUCE 8
uses **Direct2D** as its painter, and it asks Windows for a special canvas called
a **composition swap chain**.

Wine's built-in graphics layer doesn't provide that canvas, so the window opens
but nothing gets painted — the white box. The error is:

```
DxgiFactory::CreateSwapChainForComposition: Not implemented
```

**DXVK** is a translation layer that provides the missing canvas. Newer DXVK
(2.7.1) creates a small **dummy composition swap chain**, which is enough for
JUCE to paint normally.

DXVK must be told to do this:

```ini
dxgi.enableDummyCompositionSwapchain = True
```

### Why an environment variable, not `dxvk.conf`### The REAPER wrapper is only environment variables

`~/.local/bin/reaper` does not patch REAPER. It sets:

```text
DXVK_CONFIG=dxgi.enableDummyCompositionSwapchain = True
WINELOADER=~/.local/bin/wine-prefix-router
```

and then starts the real REAPER binary.

The wrapper prefers a distro package if one is installed
(`/usr/lib/REAPER/reaper`, `/usr/bin/reaper`), then falls back to manual
locations (`/opt/REAPER/reaper`, `~/REAPER/reaper`, and similar). This matters
on Fedora, where REAPER is usually a manual install, and on Arch, where the
package may coexist with an older `/opt` copy. Set `REAPER_BIN=/path/to/reaper`
to force a specific binary.

- **AudioLoom/Eventide/Drumforge/Eloy** need `DXVK_CONFIG`. The wrapper adds it
  for those launches; it is no longer exported globally in the desktop session.
- **Cradle/GGD plugins** crash with `DXVK_CONFIG`. `wine-prefix-router` and the
  prefix-aware `~/.local/bin/wine` wrapper detect GGD/Cradle plugin paths and
  strip it, so Eloy in `~/.wine-eloy` and GGD in `~/.wine` work in the same
  REAPER session and standalone GGD launchers are safe too.
- **BSA plugins** also need `WINELOADER` so yabridge starts their host with the
  patched Wine. Without it, BSA plugins use system Wine and crash.
- **Hub/installers** do not use the REAPER wrapper; they have their own
  launchers/prefixes.

`setup-daw-compat.sh` (run by the wizard) installs the router and wrapper and
writes only the non-DXVK session environment. For direct REAPER launches,
log out/in after running it, or put only these variables in the session:

```bash
mkdir -p ~/.config/environment.d
cat > ~/.config/environment.d/90-juce-wine.conf <<EOF
WINEDEBUG=-all
YABRIDGE_DEBUG_LEVEL=0
DXVK_STATE_CACHE=1
DXVK_STATE_CACHE_PATH=$HOME/.cache/dxvk
WINELOADER=$HOME/.local/bin/wine-prefix-router
EOF
```

Check after logging in:

```bash
systemctl --user show-environment | grep -E 'DXVK_CONFIG|WINELOADER'
# DXVK_CONFIG must not be present
```

The wrapper remains the simplest and least invasive option because it scopes
`DXVK_CONFIG` to the actual plugin launch.



DXVK can read a config file, but when a plugin runs through **yabridge**, the
Wine process is `yabridge-host.exe`, and a `dxvk.conf` next to it is not reliably
read. The setting has to be in the **DAW process environment**:

```bash
DXVK_CONFIG="dxgi.enableDummyCompositionSwapchain = True"
```

The setup scripts do **not** put `DXVK_CONFIG` in the session environment:
Cradle/GGD plugins crash if they inherit it. Instead, `~/.local/bin/wine`,
`wine-prefix-router`, and the optional REAPER wrapper add it per launch for
JUCE plugins and strip it when the target is Cradle/GGD. The router also
handles the JUCE prefixes (such as `~/.wine-eloy`).

### Why DXVK 2.7.1 specifically

| Version | Result |
| --- | --- |
| 3.x | BSA can GPU-hang: `DxvkSubmissionQueue: Timeout occured, GPU likely hung.` |
| 2.6.1 | Renders, but DirectComposition windows often ignore mouse clicks |
| **2.7.1** | Renders **and** mouse input works |

### Browser activation links

A plugin activation button usually calls Windows' `ShellExecute`, which calls
Wine's `winebrowser`, which is supposed to open your Linux browser.

Wine's browser launcher is fragile: it can't run a shell script directly, and
some paths silently fail. The reliable hook is a registry value:

```
HKCU\Software\Wine\WineBrowser\Browsers
```

The script points it at:

```
/bin/sh /home/you/.local/share/juce-wine-tools/open-url
```

`open-url`:

1. logs the URL to `~/.local/share/juce-wine-tools/urls.log`
2. opens it in your **Linux default browser** (`flatpak run <app> --new-tab`,
   otherwise `xdg-open`)

The `/bin/sh` part matters: Wine can launch an ELF binary, but not a script
directly.

### Stuck clicks / focus

A crashed Wine plugin can leave two kinds of stale X11 windows:

- a hidden 1×1 focus window
- a full-screen transparent window stacked above the DAW

Both can swallow every mouse click while the screen still looks normal.

`fix-x-focus` removes anonymous full-screen/1×1 override-redirect windows and
resets X input focus. Run it if clicks stop working; the REAPER wrapper runs it
on startup.

---

## Part 2 — The per-plugin patch

### The two painters

JUCE keeps a small list of renderers:

```c
contextDescriptors = {
    { "Software Renderer", constructGDI  },   // index 0
    { "Direct2D",          constructD2D  },   // index 1
};
```

JUCE 8.0.12 and older **hard-code index 1** (Direct2D). JUCE 8.0.13+ checks
whether it is running under Wine and chooses index 0 (software) instead.

Wine's Direct2D is incomplete: layer effects (`PushLayer`/`PopLayer`) are stubs,
so shadows and overlays glitch, and DirectComposition windows can lose mouse
input.

### What the patch tool changes

`patch-juce-software.py` finds that two-entry table in the plugin binary and
changes **one 8-byte pointer**:

```
entry 1's "construct" pointer:  D2D  ->  GDI (software)
```

No code is injected. It is a data-only edit, like changing which function a menu
entry points at. The tool:

1. reads the PE headers
2. finds the `"Software Renderer"` and `"Direct2D"` strings
3. locates the table by matching the name pointers
4. checks that both constructor pointers point into executable code
5. rewrites the second constructor pointer
6. keeps a `.orig` backup next to the plugin

Use `--revert` to undo.

### Why this fixes clicks and glitches

The software renderer uses **GDI**, the old but reliable Windows painting API.
It does not use Direct2D, DirectComposition, or DXVK's dummy swap chain at all,
so the click-stealing and layer glitches disappear.

### Why not patch every plugin?

The software painter cannot draw **D2D-backed image assets**. Plugins that rely
on those (for example BSA Mix Bus) go **white** after patching.

So the patch is opt-in per plugin. Runtime fixes (DXVK) are safe globally;
the software patch is not.

---

## What each file does

| File | Purpose |
| --- | --- |
| `setup-juce-wine-plugins.sh` | Installs DXVK 2.7.1, the prefix-aware wine wrapper/router, the browser redirect, `fix-x-focus`, yabridge setup, optional REAPER wrapper, optional MSI and plugin patches |
| `patch-juce-software.py` | Patches one JUCE 8.0.x plugin binary to use the software renderer; keeps `.orig`; supports `--revert` |
| `HOW-IT-WORKS.md` | This explanation |

---

## Copy-paste: install once, then patch Blackhole

“System-wide” here means **your Linux user session**, not every user on the
machine. DXVK lives inside each Wine prefix, so run the script once for every
prefix you use. No `sudo` is needed.

```bash
cd ~
./setup-juce-wine-plugins.sh \
  --prefix "$HOME/.wine" \
  --reaper \
  --patch-plugin "$HOME/.wine/drive_c/Program Files/Common Files/VST3/Eventide/Blackhole.vst3/Contents/x86_64-win/Blackhole.vst3"
```

What that command does:

- repairs `~/.wine` (DXVK 2.7.1, VC++ runtime, Windows 10 mode)
- writes the session environment (without global `DXVK_CONFIG`) and installs
  the prefix/plugin-aware wine wrapper/router
- installs the browser redirect and `fix-x-focus`
- registers the prefix with yabridgectl and syncs
- creates the optional REAPER wrapper (`--reaper`)
- patches **Blackhole** and keeps `Blackhole.vst3.orig`

Drop `--reaper` if you don't use REAPER. To patch Blackhole Immersive too, add:

```bash
  --patch-plugin "$HOME/.wine/drive_c/Program Files/Common Files/VST3/Eventide/Blackhole Immersive.vst3/Contents/x86_64-win/Blackhole Immersive.vst3"
```

Then restart the DAW and rescan plugins.

If Blackhole renders white after patching:

```bash
./patch-juce-software.py \
  "$HOME/.wine/drive_c/Program Files/Common Files/VST3/Eventide/Blackhole.vst3/Contents/x86_64-win/Blackhole.vst3" \
  --revert
```

---

## Which fix does a plugin need?

| Symptom | Likely fix |
| --- | --- |
| White/blank editor | Runtime fixes (DXVK 2.7.1) |
| Renders but no mouse input | DXVK 2.7.1 (2.6.1 loses input) |
| Renders, but shadows/text/overlays glitch | Software patch in JUCE 8.0.x plugins |
| White after software patch | Revert; the plugin needs D2D images (BSA) |
| Crashes before opening the editor | Usually not fixable in Wine; use Windows/VM |

Verified examples:

- **Wavebreaker** — runtime fix only; renders normally on DXVK 2.7.1
- **Zenbox, Temperance Pro/Lite** — software patch; clean UI and working clicks
- **Eloy Drums** — JUCE 9; works without either fix
- **BSA Mix Bus / BSA Hub** — still blocked by their own UI/activation stack
