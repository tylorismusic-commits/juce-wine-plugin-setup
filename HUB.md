# Black Salt Audio Hub on Wine

The Hub is a **.NET 10 + Avalonia 11.3.12** app, not JUCE. Under Wine it opens as
a white box because Avalonia defaults to **ANGLE EGL + WinUIComposition**
(DirectComposition), which Wine does not present correctly.

## The fix: repack the Hub

The Hub ships as a .NET single-file bundle. `build-hub-unpacked.sh` unpacks it
and rebuilds it as a normal (non-single-file) self-contained application with two
Avalonia defaults patched:

| Setting | Default | Patched |
| --- | --- | --- |
| `RenderingMode` | `AngleEgl` | `Software` (Skia) |
| `CompositionMode` | `WinUIComposition` | `RedirectionSurface` |

That produces a normal, clickable Hub window — no virtual desktop, no DXVK
tricks, no ANGLE.

## Build

Requirements: .NET SDK 10.x, `python3`, network access on first run.

```bash
# If you only have the .NET runtime:
curl -sSL https://dot.net/v1/dotnet-install.sh | bash -s -- \
  --channel 10.0 --install-dir "$HOME/.dotnet-sdk" --no-path

WINEPREFIX="$HOME/.wine-eloy" ./build-hub-unpacked.sh
```

The script:

1. publishes a stock `net10.0` self-contained `win-x64` runtime
2. extracts the Hub's single-file bundle with `sfextract`
3. patches `Avalonia.Win32.dll` defaults to `Software` + `RedirectionSurface`
4. merges the native runtime entries (`coreclr.dll`, `clrjit.dll`, …) that the
   single-file `deps.json` omits
5. installs everything to
   `~/.../Programs/Black Salt Audio Hub (Wine)/`

The original Hub installation is left untouched.

## Run

```bash
WINEPREFIX="$HOME/.wine-eloy" ./run-bsa-hub.sh
```

The wrapper sets `DXVK_CONFIG="dxgi.enableDummyCompositionSwapchain = True"`
(needed by the BSA plugins) and launches the unpacked Hub.

## What works

- Hub UI renders and responds to clicks.
- Sign-in persists (uses the existing Hub session/cache).
- Library, install/manage buttons, and activation work.
- Clipper was auto-activated, writing
  `AppData/Roaming/Application Support/Black Salt Audio/BSAClipper/license.yfs`.
- For Mix Bus, open **Manage** in the Hub to activate; the Hub writes the
  license file. The plugin's own activation window is still broken under Wine,
  which is exactly why the Hub route matters.

## Updating

Re-run `build-hub-unpacked.sh` after the Hub updates. The script fails loudly if
the Avalonia byte patterns change, rather than producing a broken build.

## Files

| File | Purpose |
| --- | --- |
| `build-hub-unpacked.sh` | Extract, patch, and install the unpacked Hub |
| `run-bsa-hub.sh` | Launch the unpacked Hub with the DXVK setting |
| `HUB.md` | This document |

## Notes

- The Hub window opens at roughly 480×640. That is the app's own sizing under
  Wine; all controls are reachable.
- The single-file Hub's `deps.json` has no native runtime section. Without the
  merge step the host aborts with `Could not resolve CoreCLR path`.
- Technical detail: two IL/static-data patches in `Avalonia.Win32.dll`:
  - `Win32PlatformOptions..ctor`: first `RenderingMode` element `ldc.i4.2`
    (AngleEgl) → `ldc.i4.1` (Software)
  - the 12-byte `CompositionMode` static array `[1,2,4]` → `[4,2,4]`
    (RedirectionSurface first)
