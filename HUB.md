# Black Salt Audio Hub on Wine

The Hub is a **.NET 10 + Avalonia 11.3.12** app, not JUCE. Under Wine its window
is a white box because Avalonia uses WinUIComposition through ANGLE/D3D11, which
Wine does not present correctly. Disabling ANGLE, D3D11, DComp, or using a Wine
virtual desktop does not fix it.

## The fix: force Avalonia software rendering

A tiny .NET startup hook patches `Avalonia.Win32PlatformOptions` so the Hub uses:

- `RenderingMode = Software` (Skia, no ANGLE/D3D11)
- `CompositionMode = RedirectionSurface` (no WinUI/DirectComposition)

The result is a normal, clickable Hub login window.

## Build

Needs a .NET SDK (10.x). If you only have the runtime:

```bash
curl -sSL https://dot.net/v1/dotnet-install.sh | bash -s -- \
  --channel 10.0 --install-dir "$HOME/.dotnet-sdk" --no-path
```

Build and install the hook next to the Hub executable:

```bash
WINEPREFIX="$HOME/.wine-eloy" ./build-hub-hook.sh
```

This copies `HubHook.dll` and `0Harmony.dll` into the Hub's program folder.

## Run

```bash
WINEPREFIX="$HOME/.wine-eloy" ./run-bsa-hub.sh
```

The wrapper sets:

- `DXVK_CONFIG="dxgi.enableDummyCompositionSwapchain = True"`
- `DOTNET_STARTUP_HOOKS` pointing at `HubHook.dll`

Then sign in normally. Once signed in, the Hub can install/activate BSA products.

## Files

| File | Purpose |
| --- | --- |
| `hub-hook/StartupHook.cs` | Harmony postfix on `Win32PlatformOptions` |
| `hub-hook/HubHook.csproj` | .NET 10 build project |
| `build-hub-hook.sh` | Build + copy hook into the Hub folder |
| `run-bsa-hub.sh` | Launch the Hub with the hook and DXVK fix |

## Notes

- Re-run `build-hub-hook.sh` after a Hub update, since the Hub folder is replaced.
- The hook only changes rendering. It does not touch licenses or activation.
- If the Hub is already running, close it first; `run-bsa-hub.sh` starts a fresh instance.
- If auth still fails, check the account page in a normal Linux browser:
  `https://black-salt-audio.moonbase.sh`
