# Black Salt Audio Hub on Wine

> **Easiest current path:** `juce-wine-setup.sh --type bsa-hub --installer
> /path/to/HubInstaller.exe`. This page explains the repack internals and the
> manual/portable-bundle workflow.

The Hub is a **.NET 10 + Avalonia 11.3.12** app, not JUCE. Under stock Wine it
opens as a white box because Avalonia defaults to **ANGLE EGL +
WinUIComposition**, which Wine does not present correctly.

It also runs in the **same prefix as the BSA plugins** (`~/.wine-bsa`) so the
Hub's install helper and the JUCE installers run under the d2d1/dcomp-patched
Wine. See [WINE-D2D.md](WINE-D2D.md) for why that matters.

## The fix: repack the Hub

The original Hub ships as a .NET single-file bundle in `~/.wine-eloy`. The build
script unpacks it and rebuilds it as a normal self-contained app with two
Avalonia defaults patched:

| Setting | Default | Patched |
| --- | --- | --- |
| `RenderingMode` | `AngleEgl` | `Software` (Skia) |
| `CompositionMode` | `WinUIComposition` | `RedirectionSurface` |

The helper daemon (`Moonbase.Hub.Daemon.exe`) only accepts a caller signed by a
self-signed `Moonbase LLC` certificate, so the build also signs
`BlackSaltAudioHub.exe` with a local certificate.

## Build

Requirements: .NET SDK 10.x, `python3`, `java`, `openssl`, network access on
first run.

```bash
# If you only have the .NET runtime:
curl -sSL https://dot.net/v1/dotnet-install.sh | bash -s -- \
  --channel 10.0 --install-dir "$HOME/.dotnet-sdk" --no-path

./build-hub-unpacked.sh
```

Defaults:

- original single-file Hub: `~/.wine-eloy` (`HUB_SRC_PREFIX` to override)
- install destination: `~/.wine-bsa` (`WINEPREFIX` to override)

The script:

1. publishes a stock `net10.0` self-contained `win-x64` runtime
2. extracts the Hub single-file bundle with `sfextract`
3. patches `Avalonia.Win32.dll` to `Software` + `RedirectionSurface`
4. merges the native runtime entries (`coreclr.dll`, `clrjit.dll`, …) that the
   single-file `deps.json` omits
5. installs to `~/.../Programs/Black Salt Audio Hub (Wine)/`
6. signs the apphost with `sign-hub.sh` (self-signed `Moonbase LLC`)

The original Hub installation is left untouched.

## Run

```bash
./run-bsa-hub.sh
```

The launcher defaults to `~/.wine-bsa`, uses the patched Wine, and sets
`DXVK_CONFIG="dxgi.enableDummyCompositionSwapchain = True"`.

## What works

- Hub UI renders and responds to clicks.
- Sign-in persists (uses the copied Hub session/cache).
- Library, install/manage buttons, and activation work.
- **CR-1 1.1.0 installed and auto-activated** through the Hub.
- Mix Bus and Clipper are licensed in the same prefix.
- The Hub's install helper runs in the patched prefix, so the JUCE installers
  no longer crash with "encountered a serious problem".

## Updating

Re-run `build-hub-unpacked.sh` after the Hub updates. The script fails loudly if
the Avalonia byte patterns change, rather than producing a broken build. It
re-signs the apphost automatically.

## Files

| File | Purpose |
| --- | --- |
| `build-hub-unpacked.sh` | Extract, patch, sign, and install the unpacked Hub |
| `sign-hub.sh` | Create/reuse the `Moonbase LLC` signing cert and sign the apphost |
| `run-bsa-hub.sh` | Launch the Hub in `~/.wine-bsa` under patched Wine |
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
