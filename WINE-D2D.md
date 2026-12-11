# BSA plugins and the patched Wine (d2d1/dcomp)

Black Salt Audio's current plugins (Mix Bus 1.0.8, Clipper 1.2.4) use JUCE 8
Direct2D + DirectComposition. On stock Wine 11.x:

- **Mix Bus** renders but glitches and closes.
- **Clipper** crashes the plugin host with a stack overflow before its window
  appears.

The crash is inside the plugin's text/layout code, triggered by Wine's Direct2D
/ DirectComposition implementation, not by DXVK or the plugin license. Forcing
the JUCE software renderer or software images does **not** fix it.

## The fix

Use the `d2d1-dcomp` Wine fork by giang17, which implements the Direct2D 1.3
and DirectComposition paths JUCE 8 needs:

<https://github.com/giang17/wine/releases>

The tested release is `build-11.0-1428-g72a2955fc3` (Wine 11.0).

```bash
./install-wine-d2d.sh
```

This installs to `~/.local/share/wine-d2d1-dcomp` and verifies `wine --version`.

## Scope it to the BSA prefix

The patched Wine is scoped to `~/.wine-eloy` with a `WINELOADER` shim, so other
Wine prefixes keep the system Wine:

```bash
./wine-prefix-router "$@"
```

`install-wine-d2d.sh` copies this to `~/.local/bin/wine-prefix-router`.
`~/.local/bin/reaper` exports it as `WINELOADER`, and the Hub launcher uses the
patched Wine directly.

## Important

- **Close the old Hub and REAPER before switching.** A Wine prefix can only have
  one `wineserver` version at a time. If the old Hub (system Wine) is still
  running in `~/.wine-eloy`, starting the patched Wine fails with
  `version mismatch`.
- After switching, launch the Hub with `./run-bsa-hub.sh` and REAPER with the
  `reaper` wrapper.
- The patched Wine is Wine 11.0. If a plugin needs a newer Wine bug fix, use a
  newer `d2d1-dcomp` release and re-run `install-wine-d2d.sh`.
- `DXVK_CONFIG="dxgi.enableDummyCompositionSwapchain = True"` is still required
  and is set by both launchers.

## Verified

With the patched Wine, the following render and respond in the `.wine-eloy`
prefix:

- BSA Mix Bus 1.0.8
- BSA Clipper 1.2.4
- Canvas Audio Zenbox (software-patched)
- The repacked BSA Hub (Avalonia software rendering)
