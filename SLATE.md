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

## Known-good builds (December 2026)

| Plugin | Build |
| --- | --- |
| Infinity EQ 2 | `2.0.13.0-060e455b84` |
| Infinity Horizon | `1.0.4.0-060e455b84` |
| Infinity Bass | `1.1.2.0-060e455b84` |
| Virtual Mix Rack | `2026.09.21-54f1a30bf4` |
| Kilohearts Bundle | `2.4.5` |

`Inf EQ.vst3` is still the installed filename for Infinity EQ 2; DAWs may show
either name.

## What was broken

The March 2025 Infinity EQ and the older Infinity Horizon builds crash at load:

```text
fixme:unwind:eval_expression unhandled opcode ...
err:virtual:virtual_setup_exception stack overflow ...
```

The current builds still print the `unwind` lines but survive them. A successful
load is easy to confirm with yabridge debug output:

```bash
YABRIDGE_DEBUG_LEVEL=1 carla-single vst3 \
  "$HOME/.vst3/yabridge/Slate Digital/Inf EQ.vst3"
```

The new Infinity EQ exchanged **1,272** host/plugin messages and Horizon **131**
in testing. The old builds exchanged **0** before the stack overflow.

Virtual Mix Rack's April 2025 build also loaded (1,054 messages), but update it
to the 2026 build when convenient. Kilohearts was not installed during testing.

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
