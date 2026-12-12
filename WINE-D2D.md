# BSA plugins: separate patched-Wine prefix

Black Salt Audio's current plugins (Mix Bus 1.0.8, Clipper 1.2.4) use JUCE 8
Direct2D + DirectComposition. On stock Wine 11.x:

- **Mix Bus** renders but glitches and closes.
- **Clipper** crashes the plugin host with a stack overflow before its window
  appears.

Forcing JUCE's software renderer or software images does **not** fix this.

## Architecture

| Prefix | Wine | Contents |
| --- | --- | --- |
| `~/.wine-eloy` | system Wine (11.23) | Eloy, AudioLoom, Eventide, Drumforge, other non-BSA plugins; name is historical |
| `~/.wine-bsa` | patched d2d1/dcomp Wine (11.0) | BSA Hub, Mix Bus, Clipper, CR-1 |
| `~/.wine-slate` | patched d2d1/dcomp Wine (11.0) | Slate Digital + cloud iLok plugins |

The split matters because the patched Wine fixes the BSA GUIs but renders the
Hub's text with missing glyphs. The Hub needs system Wine; the plugins need the
patched Wine.

`yabridge` chooses the prefix from the Windows plugin path, so the two prefixes
can coexist. `~/.local/bin/wine-prefix-router` routes by `WINEPREFIX`:

- `.wine-bsa`, `.wine-slate` → `~/.local/share/wine-d2d1-dcomp/bin/wine`
- everything else → `/usr/bin/wine`

## Install the patched Wine

```bash
./install-wine-d2d.sh
```

Tested release: `wine-d2d1-dcomp-11.0-1428-g72a2955fc3`
(<https://github.com/giang17/wine/releases>).

## Create the BSA prefix

If the BSA plugins are already installed in `~/.wine-eloy`:

```bash
./setup-bsa-prefix.sh
```

This creates `~/.wine-bsa`, copies the BSA bundles and license files, copies
the DXVK 2.7.1 DLLs, copies the repacked Hub and its session data, registers
the new VST3 directory with `yabridgectl`, and prints the resulting link
targets.

For a fresh machine, install BSA with the installer inside `~/.wine-bsa`, then
`yabridgectl add "$HOME/.wine-bsa/drive_c/Program Files/Common Files/VST3"`.

## Launch

`~/.local/bin/reaper` exports `WINELOADER=~/.local/bin/wine-prefix-router`, so
REAPER's BSA plugins use the patched Wine and everything else uses system Wine.
Launch REAPER through that wrapper (the desktop entry does).

The Hub launcher (`run-bsa-hub.sh`) defaults to `~/.wine-bsa`, so Hub-driven
installs also run under the patched Wine.

## Verify

```bash
readlink ~/.vst3/yabridge/BSAClipper.vst3/Contents/x86_64-win/BSAClipper.vst3
# → ~/.wine-bsa/.../BSAClipper.vst3
```

In REAPER's yabridge log, BSA should show:

```
wine prefix:  '/home/<user>/.wine-bsa'
wine version: '11.0-1428-g72a2955fc3'
```

## If the Hub font breaks

Switching `~/.wine-eloy` to the patched Wine makes its prefix update drop some
font registrations (Arial, Courier New, Tahoma, Times New Roman, Webdings).
The Hub then renders text with missing glyphs. Restore them with:

```bash
./fix-eloy-fonts.sh
```

In normal use the patched Wine only touches `~/.wine-bsa`, so this should not
recur.

## Note on licenses

The BSA licenses are copied into `~/.wine-bsa`. If the Hub (running in
`~/.wine-eloy`) re-activates and writes new license files, copy them into the
matching paths under `~/.wine-bsa`.


## Other JUCE + Direct2D plugins

The software-renderer patch is not BSA-only. Any JUCE 8 plugin importing
`d2d1.dll` / `dxgi.dll` / `d3d11.dll` can use it. For example ML Wavebreaker
(ML Sound Lab):

```bash
python3 patch-juce-software.py \
  "$HOME/.wine/drive_c/Program Files/Common Files/VST3/MLWavebreaker.vst3" --apply
```

It creates a `.orig` backup; `--revert` restores it. Rescan the plugin in the
DAW afterwards. This is independent of Slate and of the BSA prefix.

If the GDI patch still glitches or crashes (ML Amped Omni does), use the
patched D2D Wine instead:

1. Copy the plugin into `~/.wine-slate`.
2. Restore its original D2D binary from `.orig` (do not use the GDI build).
3. Copy its `Program Files` / `ProgramData` / `AppData` data folders.
4. `yabridgectl sync`.

The router already sends `~/.wine-slate` to the patched Wine. Verified with
ML Amped Omni: 8,959 host/plugin messages, no crash.

Eventide's plugins are D2D as well; they live in `~/.wine-slate` and all 38
load-tested successfully there.

ML Wavebreaker is the same: the GDI patch stops the crash but the knobs still
wiggle/flicker. See [ML-SOUND-LAB.md](ML-SOUND-LAB.md) for the per-plugin table. Copy it to `~/.wine-slate`, restore its original D2D binary,
disable the `~/.wine` copies (both `Program Files` and `Program Files (x86)`),
then `yabridgectl sync`.
