# Slate Digital / Kilohearts (Complete Access)

Slate Digital and Kilohearts are installed through **Complete Access**. The
plugins work under system Wine once two separate things are true:

1. the iLok Cloud session is open (see [PACE-ILOK.md](PACE-ILOK.md)), and
2. the plugin build is a current 2026 build, not the 2025 Infinity builds.

## Slate Digital Connect is not the installer

Slate Digital Connect 1.29.1 starts under Wine but its sign-in does not complete:
the browser login finishes and the app keeps polling a token endpoint with
`401 Unauthorized`. Do not wait for the redirect; install from the website
instead.

## Get current versions and direct links

```bash
./slate-versions.sh              # all Slate Digital + Kilohearts
./slate-versions.sh infinity     # filter
./slate-versions.sh vmr
```

The catalog endpoint is public:

```text
https://installers.slatedigital.com/api/installers-page/deployables
```

Open the printed `direct-download` URL in a browser that is signed into
<https://app.completeaccess.audio>. If it says the installer cannot be found,
sign in on the website first.

Direct link format:

```text
https://app.completeaccess.audio/installers/direct-download?deployableId=ID&platform=WIN&version=VERSION
```

## Install

1. Close REAPER/Ardour.
2. Run the downloaded installer with system Wine in the plugin prefix:
   ```bash
   WINEPREFIX="$HOME/.wine" wine "/path/to/Installer.exe"
   ```
3. Resync and rescan:
   ```bash
   yabridgectl sync
   ```
4. Reopen the DAW and rescan VST3.

## Working status (December 2026)

| Plugin | Build | Status |
| --- | --- | --- |
| Infinity EQ 2 | `2.0.13.0-060e455b84` | **works** with `UseCpuRendering=1` |
| Infinity Horizon | `1.0.4.0-060e455b84` | still crashes on Direct2D |
| Virtual Mix Rack | 2025 build tested | loads (1,054 messages); update recommended |
| Kilohearts Bundle | `2.4.5` | installed; not separately tested |

## Infinity EQ 2: force CPU rendering

Infinity EQ 2 is JUCE + Direct2D. On system Wine it hits:

```text
EXCEPTION_ACCESS_VIOLATION addr=... (Inf EQ.vst3+...)
err:virtual:virtual_setup_exception stack overflow ...
```

The plugin exposes a settings switch for this. Set it with:

```bash
./slate-cpu-render.sh
```

or manually in:

```text
~/.wine/drive_c/ProgramData/Slate Digital/Inf EQ/settings.xml
```

```xml
<entry id="UseCpuRendering" type="uint32" value="1"/>
```

Then reopen the DAW and reload the plugin. Verified result: **1,274**
host/plugin messages and no access violation.

The settings file is created the first time the plugin runs. If the
`UseCpuRendering` entry is missing, load the plugin once so it writes settings,
then run the script again.

This is the same idea as the JUCE software-renderer patch used for BSA, but
Slate's protected binary hides the JUCE renderer table, so the settings switch
is the reliable route.

## What was broken

- The 2025 Infinity EQ/Horizon builds crashed at load.
- The 2026 Infinity EQ still crashed until CPU rendering was enabled.
- **Infinity Horizon 1.0.4.0 does not expose `UseCpuRendering`.** Adding the key
  manually did not help; it still produces the `stack overflow`. It needs a
  different Wine build (the patched D2D Wine in an isolated prefix) or Windows.
- Virtual Mix Rack's 2025 build loaded successfully (1,054 messages).

## REAPER keeps a stale scan entry

If a plugin was reinstalled or replaced while REAPER was open, REAPER can keep a
bad cache entry and appear to hang on that plugin. Close REAPER first, then:

```bash
C="$HOME/.config/REAPER/reaper-vstplugins64.ini"
cp "$C" "$C.bak.$(date +%s)"
grep -vE '^(Inf_EQ|Inf_Horizon)\.(vst3|dll|so)=' "$C" > "$C.new"
mv "$C.new" "$C"
```

Reopen REAPER and let it rescan. Never run a plugin installer while REAPER is
open; the scan can hit a half-written VST3 and block the UI.

## If a plugin still fails

- Confirm `iloktool cloud --status` says `Open`.
- Confirm the plugin links to `~/.wine`, not `~/.wine-bsa`.
- Try the plugin in `carla-single` first; it isolates yabridge from the DAW.
- Report the build version from `./slate-versions.sh` and the yabridge log.
