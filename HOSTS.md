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

It writes `~/.config/environment.d/90-juce-wine.conf` **without** a global
`DXVK_CONFIG`, installs a prefix/plugin-aware `~/.local/bin/wine` wrapper,
applies the remaining environment to the user manager, and creates launchers
for detected Ardour, Carla, Bitwig, Mixbus, and Waveform installs. The wizard
runs this automatically for BSA and other categories.

## Required environment

```text
WINELOADER=$HOME/.local/bin/wine-prefix-router
```

- `DXVK_CONFIG` is needed by JUCE 8 plugins (AudioLoom, Eventide, Drumforge…),
  but it is **not** put in the session environment. `~/.local/bin/wine`, the
  generated DAW wrappers and `wine-prefix-router` add it per launch, and strip
  it when the plugin path is Cradle/GGD — those plugins crash with the dummy
  composition swapchain option. Eloy/JUCE and GGD can therefore share one DAW
  session.
- `WINELOADER` is needed by BSA plugins so their host uses `~/.wine-bsa` with
  the patched Wine. Without it, BSA plugins use system Wine and crash.

### Option A: session environment (recommended)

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

Log out and back in. Check that there is **no** global `DXVK_CONFIG`:

```bash
systemctl --user show-environment | grep -E 'DXVK_CONFIG|WINELOADER'
# DXVK_CONFIG should not be listed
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

See **[PACE-ILOK.md](PACE-ILOK.md)** for the full repair procedure and the
license check. The short version: iLok plugins are different from normal VST3s: at load time they call a
licensing service (`LDSvc.exe`) that must run in the **same prefix and the same
Wine build** as the plugin host. When that service is missing, duplicated, or
started by the wrong Wine build, the plugin hangs before its window ever appears.

Typical symptom: yabridge's log ends at

```text
Preparing to load VST3 plugin at '...'
```

and nothing else happens. The plugin never creates a window. This is PACE, not
yabridge and not the router.

### Do

- Keep iLok plugins and **iLok License Manager** in one prefix per Wine build.
  Slate/JST cloud plugins go in `~/.wine-slate` (patched Wine); local ones such
  as Soundtoys can stay in `~/.wine`.
- Only one iLok Cloud session can be open per machine. All cloud plugins must
  share the prefix that holds it.
- Do **not** install iLok plugins into `~/.wine-bsa`; that prefix uses the
  patched Wine and PACE will not work there.
- Make sure the patched Wine never touches `~/.wine` (see below).

### Diagnose

```bash
./check-ilok.sh
./check-ilok.sh "Howard Benson"
```

It prints each plugin's real path/prefix, every running `LDSvc.exe` and
`services.exe` with the Wine build and prefix that started it, and the stale
yabridge host count.

### The duplicate-service trap

`~/.wine` must be managed by **system Wine only**. If the patched Wine is ever
started without `WINEPREFIX` set, it falls back to `~/.wine` and starts a second
`services.exe` plus a second PACE `LDSvc.exe`. The two licensing services then
fight over the same prefix and every legit iLok plugin hangs.

The router now forces `WINEPREFIX=~/.wine-bsa` whenever it routes a BSA plugin,
so this cannot happen from yabridge. If it already happened, clean it up:

```bash
# close REAPER/Ardour first
WINEPREFIX="$HOME/.wine" wineserver -k
WINEPREFIX="$HOME/.wine" wineboot -u
```

Then open **iLok License Manager** once from that prefix, confirm the license is
activated for this machine, and load the plugin.

If `PACE License Support` itself is wedged (`sc query` shows `STOP_PENDING`),
reinstall the current License Support installer into `~/.wine`:

```bash
WINEPREFIX="$HOME/.wine" wine "/path/to/LicenseSupportInstallerWin64.exe"
```

### Separate launch modes

The router falls back to system Wine for non-BSA prefixes, so normal iLok
plugins should load with it. If a specific PACE build still dislikes the router,
scope it to BSA sessions only:

```bash
# normal sessions: iLok / system-Wine plugins
ardour9

# BSA sessions
WINELOADER="$HOME/.local/bin/wine-prefix-router" ardour9
```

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
