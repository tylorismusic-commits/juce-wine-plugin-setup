# Slate Digital / Kilohearts (Complete Access)

Slate Digital and Kilohearts come from **Complete Access**. Slate plugins are
JUCE + Direct2D and need the **patched d2d1/dcomp Wine** to be fast and stable.
That Wine build lives in its own prefix, `~/.wine-slate`.

## Quick path

```bash
./juce-wine-setup.sh --type slatehelp      # checklist
./juce-wine-setup.sh --type ilok           # PACE 5.10.5 + license check
./juce-wine-setup.sh --type smart --installer "/path/to/Slate Installer.exe"
```

Keep Slate/JST, Eiosis, Eventide and UAD in `~/.wine-slate`. Only one iLok
Cloud session can be open per machine.

## Slate suddenly lost its license

Check iLok Cloud first:

```bash
WINEPREFIX="$HOME/.wine-slate" \
  "$HOME/.local/share/wine-d2d1-dcomp/bin/wine" \
  "C:\\Program Files (x86)\\iLok License Manager\\iloktool.exe" cloud --status
```

If it says `Closed`, reopen it:

```bash
WINEPREFIX="$HOME/.wine-slate" \
  "$HOME/.local/share/wine-d2d1-dcomp/bin/wine" \
  "C:\\Program Files (x86)\\iLok License Manager\\iloktool.exe" \
  cloud --open --account YOUR_ILOK_ID
```

Restarting the prefix closes the cloud session. `install-wine-warmup.sh
--ilok-account YOUR_ILOK_ID` makes the login warm-up reopen it automatically.
Then reload the Slate plugin; an already-failed instance may stay in its
unlicensed state until reopened.

## Prefix layout and iLok Cloud

iLok Cloud allows **one open cloud session per machine**. The prefix that opens
the session owns every cloud license. Opening it in another prefix closes the
first one.

| Prefix | Wine | Holds |
| --- | --- | --- |
| `~/.wine-slate` | patched d2d1/dcomp (11.0) | Slate/JST (cloud), Eventide, UAD, ML Sound Lab D2D plugins |
| `~/.wine` | system Wine (11.23) | **Soundtoys** (local activation), other plugins |
| `~/.wine-bsa` | patched d2d1/dcomp (11.0) | BSA Hub/plugins |

- Soundtoys is **locally activated** and works in `~/.wine` with the cloud
  session closed (verified: 2,830 host/plugin messages).
- JST Howard Benson and Slate are **cloud** licenses. They belong in
  `~/.wine-slate` with the open session.
- Do not install cloud plugins into a prefix that does not hold the session;
  they will see no cloud license.

The router sends `.wine-bsa` and `.wine-slate` to the patched Wine and
everything else to system Wine.

## Build `~/.wine-slate`

1. Create the prefix with the patched Wine:
   ```bash
   P="$HOME/.local/share/wine-d2d1-dcomp"
   WINEPREFIX="$HOME/.wine-slate" "$P/bin/wineboot" -u
   ```
2. Install the **current PACE License Support** into it (5.10.5 tested; the GUI wizard; the silent
   installer is unreliable):
   ```bash
   WINEPREFIX="$HOME/.wine-slate" "$P/bin/wine" \
     "/path/to/License Support Win64.exe"
   ```
3. Open the cloud session in that prefix:
   ```bash
   ILOK="$HOME/.wine-slate/drive_c/Program Files (x86)/iLok License Manager/iloktool.exe"
   WINEPREFIX="$HOME/.wine-slate" "$P/bin/wine" "$ILOK" cloud --open \
     --account 'YOUR_ILOK_ID' --password 'YOUR_PASSWORD'
   WINEPREFIX="$HOME/.wine-slate" "$P/bin/wine" "$ILOK" cloud --status
   ```
4. Install or copy the Slate/JST plugins into the prefix, then:
   ```bash
   yabridgectl add "$HOME/.wine-slate/drive_c/Program Files/Common Files/VST3"
   yabridgectl add "$HOME/.wine-slate/drive_c/Program Files/VSTPlugIns"
   yabridgectl sync
   ```
5. Disable any duplicate copies in other prefixes so yabridge does not pick
   the wrong one (rename the old `Slate Digital` plugin folder to
   `Slate Digital.disabled`).

## Current status (December 2026)

| Plugin | Build | Result |
| --- | --- | --- |
| Infinity EQ 2 | `2.0.13.0-060e455b84` | works, 5,810 messages on D2D |
| Infinity Horizon | `1.0.4.0-060e455b84` | works, no crash |
| JST Howard Benson Vocals | current | works, 176 messages |
| Virtual Mix Rack | 2025 build tested | loads; update recommended |
| Kilohearts Bundle | `2.4.5` | installed |

The `unwind` `fixme` lines can still appear in logs; the plugin loading and the
host/plugin exchange are what matter.

## Slate Digital Connect is not the installer

Slate Digital Connect 1.29.1 starts under Wine but its sign-in does not complete
(`401 Unauthorized` while polling a token). Do not wait for the redirect; install
from the website.

```bash
./slate-versions.sh              # all Slate Digital + Kilohearts
./slate-versions.sh infinity     # filter
```

Open the printed `direct-download` URL in a browser signed into
<https://app.completeaccess.audio>. Close the DAW before running the installer.

## Fallback: CPU rendering in ~/.wine

If a plugin must stay in a system-Wine prefix, Infinity EQ 2 can run with CPU
rendering:

```bash
./slate-cpu-render.sh
```

It sets `UseCpuRendering=1` in the Slate settings. This avoids the Direct2D
crash but is slow. It does **not** fix Horizon, and the script refuses to run
for `~/.wine-slate` because that prefix already uses patched D2D Wine.

## REAPER keeps a stale scan entry

If a plugin was replaced while REAPER was open, clear the cached entry:

```bash
C="$HOME/.config/REAPER/reaper-vstplugins64.ini"
cp "$C" "$C.bak.$(date +%s)"
grep -vE '^(Inf_EQ|Inf_Horizon)\.(vst3|dll|so)=' "$C" > "$C.new"
mv "$C.new" "$C"
```

Then reopen REAPER and rescan. Never run a plugin installer while REAPER is
open.

## If a plugin still fails

- `WINEPREFIX="$HOME/.wine-slate" ... iloktool cloud --status` must say `Open`.
- Check that the plugin link points into `~/.wine-slate`.
- Test in `carla-single` first; it isolates yabridge from the DAW.
- Run `./check-ilok.sh` with `WINEPREFIX="$HOME/.wine-slate"`.
