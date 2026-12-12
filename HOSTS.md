# Other DAWs and hosts

yabridge exposes the Windows VST3 plugins as Linux VST3 bundles under
`~/.vst3/yabridge`. Any host that supports Linux VST3 can use them, including
Ardour, Mixbus, Bitwig, Carla, and Waveform.

The catch is the environment. The `~/.local/bin/reaper` wrapper only applies to
REAPER; another DAW needs the same variables in its process environment.

## Automated setup

Run:

```bash
./setup-daw-compat.sh
```

It writes `~/.config/environment.d/90-juce-wine.conf`, applies the environment
to the user manager, and creates launchers for detected Ardour, Carla, Bitwig,
Mixbus, and Waveform installs. The wizard runs this automatically for BSA and
other categories.

## Required environment

```text
DXVK_CONFIG=dxgi.enableDummyCompositionSwapchain = True
WINELOADER=$HOME/.local/bin/wine-prefix-router
```

- `DXVK_CONFIG` is needed by JUCE 8 plugins (AudioLoom, Eventide, Drumforge…).
- `WINELOADER` is needed by BSA plugins so their host uses `~/.wine-bsa` with
  the patched Wine. Without it, BSA plugins use system Wine and crash.
- Eloy/AudioLoom/non-BSA plugins use system Wine; `DXVK_CONFIG` alone is enough
  for them.

### Option A: session environment (recommended)

```bash
mkdir -p ~/.config/environment.d
cat > ~/.config/environment.d/90-juce-wine.conf <<EOF
DXVK_CONFIG=dxgi.enableDummyCompositionSwapchain = True
WINELOADER=$HOME/.local/bin/wine-prefix-router
EOF
```

Log out and back in. Check:

```bash
systemctl --user show-environment | grep -E 'DXVK_CONFIG|WINELOADER'
```

Then launch the DAW normally.

### Option B: per-DAW wrapper

Example for Ardour:

```bash
cat > ~/.local/bin/ardour <<'EOF'
#!/bin/sh
export DXVK_CONFIG="dxgi.enableDummyCompositionSwapchain = True"
if [ -x "$HOME/.local/bin/wine-prefix-router" ]; then
    export WINELOADER="$HOME/.local/bin/wine-prefix-router"
    unset WINESERVER
fi
exec /usr/bin/ardour9 "$@"
EOF
chmod +x ~/.local/bin/ardour
```

Use the equivalent real binary for Bitwig/Waveform/Carla.

## Ardour

Ardour 9 supports VST3 and scans `~/.vst3`, so yabridge bundles appear after:

```bash
yabridgectl sync
```

Start Ardour with the environment above, then rescan plugins in
**Window → Plugin Manager**. If Ardour already scanned the plugins without the
environment, clear the VST3 cache/rescan so failed scans are not reused.

yabridge’s own compatibility table lists Ardour 8.1 VST3 as working but warns
that some plugins can freeze Ardour. Ardour 9.10 is newer; test heavy plugins
(such as BSA) in a disposable session first and save often.

## Mixbus / Bitwig / Carla

- **Mixbus** is Ardour-based; same VST3 path and environment.
- **Bitwig** supports VST3 and is in yabridge’s tested-host list.
- **Carla** can load the yabridge `.so` directly or scan `~/.vst3`.

## iLok / PACE plugins

iLok/PACE plugins are different from normal VST3s: they use a licensing service
that must run in the same Wine prefix/version as the plugin host.

- Keep iLok plugins and **iLok License Manager** in a normal system-Wine prefix
  such as `~/.wine-eloy` or `~/.wine`.
- Do **not** install iLok plugins into `~/.wine-bsa`; that prefix uses the
  patched Wine and PACE can fail to scan/authorize there.
- Check where a plugin lives:
  ```bash
  readlink ~/.vst3/yabridge/PluginName.vst3/Contents/x86_64-win/PluginName.vst3
  ```
- If a plugin is in `~/.wine-bsa`, reinstall it into `~/.wine-eloy` (or `~/.wine`)
  and run the iLok License Manager in that same prefix.
- If iLok plugins are already in a normal prefix but fail only when
  `WINELOADER` is set, use a **separate DAW launch** for BSA sessions:
  ```bash
  # normal Ardour for iLok/system-Wine plugins
  ardour9

  # BSA sessions (or the generated ~/.local/bin/ardour wrapper)
  WINELOADER="$HOME/.local/bin/wine-prefix-router" ardour9
  ```
  The router should normally fall back to system Wine for non-BSA prefixes; if
  PACE still rejects it, removing the global `WINELOADER` and scoping it to the
  BSA launch is the reliable workaround.

## Hub/installers

The BSA Hub and vendor installers do not depend on a DAW wrapper. The Hub uses
its own `run-bsa-hub.sh`; the wizard runs installers directly in the selected
prefix.

## Troubleshooting

- Confirm the plugin link points into the expected prefix:
  ```bash
  readlink ~/.vst3/yabridge/PluginName.vst3/Contents/x86_64-win/PluginName.vst3
  ```
- Confirm the DAW process has the variables:
  ```bash
  for p in $(pgrep -f ardour); do
      tr '\0' '\n' < /proc/$p/environ | grep -E 'DXVK_CONFIG|WINELOADER'
  done
  ```
- If BSA plugins freeze the host, check the yabridge log from a terminal:
  ```bash
  YABRIDGE_DEBUG_LEVEL=2 ardour > ~/ardour.log 2>&1
  ```
  See [README.md](README.md) for log filtering.
