# Black Salt Audio Hub on Wine — current status

The Hub is a **.NET 10 + Avalonia 11.3.12** application. Under Wine it opens as
a white box. This is not the JUCE/Direct2D problem the plugins have.

## What was tried

- **Wine virtual desktop** (`wine explorer /desktop=hub,...`): window appears,
  content is still white.
- **Disable ANGLE / D3D11 / DXGI / DComp**: still white, or the Hub fails to
  initialize.
- **Avalonia startup hook** (Harmony patch of `Win32PlatformOptions` to force
  `Software` + `RedirectionSurface`): the Hub's embedded runtimeconfig sets
  `System.StartupHookProvider.IsSupported = false`. Patching it to `true` makes
  the host report `IsSupported = true`, but the hook still never runs — the
  runtime is trimmed and the startup-hook provider is not present.

No reliable in-Wine GUI fix was found with configuration or a startup hook.

## Practical options

1. **Use the account website in a normal Linux browser** to download/activate
   licenses, then copy the resulting `license.mb` files into the prefix.
2. **Run the Hub on Windows / a Windows VM** once for account and license
   management. The plugins themselves can still run in Wine.
3. **Repack/patch the Hub bundle** (extract the single-file Avalonia assemblies
   and rewrite `Win32PlatformOptions`). This is possible but a separate,
   invasive project; it was not attempted here.

The plugin installers are unaffected: see `INSTALLERS.md`.
