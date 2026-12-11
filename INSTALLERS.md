# Running Windows plugin installers under Wine

Black Salt Audio installers (BSA Mix Bus, BSA Clipper, etc.) are **JUCE GUI
apps**, not plain setup wizards. They paint with Direct2D, so under Wine they
need the same composition-swapchain fix as the plugins.

## Prerequisites

Use a prefix that already has the runtime fixes:

- DXVK **2.7.1**
- `DXVK_CONFIG="dxgi.enableDummyCompositionSwapchain = True"`
- the `WineBrowser` redirect (for login/activation links)

Running `setup-juce-wine-plugins.sh --prefix "$PREFIX"` sets all of this up.

## Run an installer

```bash
WINEPREFIX="$HOME/.wine-eloy" \
  ./run-wine-installer.sh "/path/to/BSAClipper-1.2.4.exe"
```

`run-wine-installer.sh` sets `DXVK_CONFIG` and calls `wine` in the requested
prefix. That is what makes the installer window render instead of staying white.

You can also do it manually:

```bash
WINEPREFIX="$HOME/.wine-eloy" \
DXVK_CONFIG="dxgi.enableDummyCompositionSwapchain = True" \
wine "/path/to/Installer.exe"
```

## In the installer window

1. Click **I agree** (or use <kbd>Tab</kbd> then <kbd>Space</kbd>).
2. Click **INSTALL** (or <kbd>Tab</kbd> then <kbd>Enter</kbd>).
3. Wait for the result page.

The installers do **not** reliably support `/Silent` or `/VERYSILENT`; they are
GUI apps. Use the window.

If the terminal prints:

```
fixme:dbghelp:elf_search_auxv can't find symbol in module
```

that is **harmless** Wine debug output, not an installer failure. Check whether
the VST3 appeared in the prefix instead of trusting that line. The installer may
close itself after a successful install.

If the window is visible but stops accepting clicks — usually after a Wine
plugin crash — run:

```bash
fix-x-focus
```

then click again. Physical mouse clicks are the real test; automated X11 clicks
can land in the wrong place and should not be used to judge whether the UI works.

## What gets installed

The default destinations are inside the **selected prefix**:

```
<PREFIX>/drive_c/Program Files/Common Files/VST3/
<PREFIX>/drive_c/Program Files/Common Files/Avid/Audio/Plug-Ins/
```

Verify:

```bash
ls "$HOME/.wine-eloy/drive_c/Program Files/Common Files/VST3"
yabridgectl sync
```

## Known installer behavior

| Installer | JUCE version | Notes |
| --- | --- | --- |
| BSA Mix Bus 1.0.8 | 8.0.12 | GUI-only; "I agree" → INSTALL |
| BSA Clipper 1.2.4 | 8.0.0 | Same GUI flow; verified installed to `Program Files/Common Files/VST3/BSAClipper.vst3` |
| Black Salt Audio Hub | Avalonia/.NET | Installed separately; its UI is a different stack |

Some installers open the **Black Salt Audio Hub** at the end. The plugin files
are already installed at that point; the Hub is only for account/update
management. If the Hub is a white box, see `HUB.md` — it currently has no reliable Wine
fix. The plugin files are already installed and do not depend on the Hub.

## If the installer is still blank

1. Confirm the prefix has DXVK 2.7.1, not 2.6.1 or 3.x:
   ```bash
   grep -a "DXVK: v" "$HOME/.wine-eloy/drive_c/windows/system32/dxgi.dll" || true
   ```
2. Confirm `DXVK_CONFIG` is in the installer's environment.
3. Try the newer DXVK verb:
   ```bash
   WINEPREFIX="$HOME/.wine-eloy" winetricks -q dxvk2071
   ```
4. Do not patch installers with `patch-juce-software.py` unless you know their
   UI renders in software; installer UIs often depend on D2D images.
