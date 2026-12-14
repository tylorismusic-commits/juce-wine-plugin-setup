# UAD (UA Connect + PACE)

UADx plugins get their license from **UA Connect → PACE**. On this setup the
working prefix is **`~/.wine-slate`** (the patched Wine also used by
Slate/Eventide), not `~/.wine`.

Why: the same UA account under `~/.wine` exposed only Pultec. Under
`~/.wine-slate` it exposed **12 licensed plugins** with PACE reporting
`valid - true / full - true`. UA Connect, PACE, and the plugins must all be in
the same prefix.

## What has to be running

- UA Connect, signed in.
- PACE (`PaceLicenseDServices`) in the **same prefix** as the plugins.
- The plugin and UA Connect in **`~/.wine-slate`**.

Check UA Connect's helper log for:

```text
SetPaceInstallErrorCode - success
OnPaceVersionChanged - installed 'yes', running 'yes', version '5.10.5'
OpenAuthenticatedSession: success
```

If PACE is not running, UA Connect logs `auth.pace_not_running` and license
sync fails.

## Faster first load

UAD plugins are the heaviest because each one starts Wine plus WebView2. Two
helpers remove most of the repeat cost:

```bash
# Start Wine/PACE/UA Helper and cache WebView2 at login
./install-wine-warmup.sh

# Host all licensed uaudio_* plugins in one Wine process
./install-yabridge-groups.sh
```

Hemisphere is deliberately left ungrouped because it has no entitlement and an
unlicensed PACE plugin can hang. If a UAD plugin misbehaves in a group, undo
with `./install-yabridge-groups.sh --remove`. See [OPTIMIZE.md](OPTIMIZE.md).

## Fresh install (verified)

The **UA Connect 1.11.2** installer works in a clean prefix with the patched
Wine. That is the tested build; the wizard does not pin the version, so use the
current installer from UAD. This was tested with an empty prefix:

```bash
WINEPREFIX="$HOME/.wine-slate" \
  "$HOME/.local/share/wine-d2d1-dcomp/bin/wine" \
  "Z:\\path\\to\\UA Connect Installer.exe" /S
```

Result: exit code 0, `Program Files/UA Connect/UA Connect.exe`, and
`Program Files/Universal Audio/UAHelperService/uahelperservice.exe`. UA Connect
launched and reported version `1.11.2`. The UA Connect installer does **not**
install PACE, so install the current PACE License Support first.

PACE's installer is an InstallShield wizard and does **not** honor `/S`. The
wizard launches it normally; click through the pages. (A silent `/S` attempt
just leaves the InstallShield window waiting.)

### One command (recommended)

```bash
./juce-wine-setup.sh --type studio \
  --installer "/path/to/UA Connect Installer.exe" \
  --license-installer "/path/to/License Support Win64.exe"
```

`--type studio` runs the iLok/PACE step, then UAD. `--type uad` does only UAD.
Both default to `~/.wine-slate` and the patched Wine.

The wizard:

- creates `~/.wine-slate` if needed
- installs the current PACE License Support
- installs UA Connect
- starts `PaceLicenseDServices`
- starts the component watcher with the correct `WINEPREFIX`
- opens UA Connect
- registers the VST3 folder with yabridge

## The component-extraction bug under Wine

UA Connect downloads each plugin as `.tgz` bundles, then extracts them with a
Windows helper. Under Wine the helper is missing:

```text
processExtract - threw exception CreateProcess failed: File not found.
BundleExtractionFailed('uaudio_pultec_eqp-1a'):
  'auth.download_extraction_tar_error'
```

The download is deleted after the failed extraction, so the plugin never gets
its `algo.bundle` / `gui.bundle`, and the VST3 reports:

```text
PluginLib: uaudio_pultec_eqp-1a could not be found at
C:\Program Files\Common Files\Universal Audio\Plug-Ins\....
```

## Automatic install (recommended)

Start after signing in to UA Connect:

```bash
WINEPREFIX="$HOME/.wine-slate" ./uad-watch-install.sh
```

Then click **Download** / **Download All** in UA Connect. The watcher captures
each `.tgz` before UA Connect deletes it and installs the VST3 and components
automatically. It also runs `yabridgectl sync` when it exits (30 minute limit).

The desktop **UA Connect (UAD)** launcher starts this watcher automatically, so
after the first setup you can just open UA Connect and download more plugins.

Without `WINEPREFIX`, the helper now prefers `~/.wine-slate` and falls back to
`~/.wine`.

## Manual fallback

1. Start PACE and UA Connect, sign in.
2. In a terminal: `./uad-capture.sh`
3. In UA Connect, click **Download**.
4. Stop the capture (Ctrl+C), then run `./uad-install-captured.sh`.
5. Rescan VST3 in the DAW.

## If the UI is blurry or REAPER crashes

Check the yabridge link for a nested copy:

```text
~/.vst3/yabridge/uaudio_pultec_eqp-1a.vst3/uaudio_pultec_eqp-1a.vst3/Contents/...
```

That means an older installer run copied the new bundle inside the old one,
and the DAW is loading the old outer shell without WebView2 resources. Remove
the link directory and resync:

```bash
rm -rf ~/.vst3/yabridge/uaudio_pultec_*.vst3
yabridgectl sync
```

`uad-install-captured.sh` removes an existing VST3 before copying, so re-running
it cannot create nested bundles.

## Status

Tested in `~/.wine-slate`; each plugin loaded in `carla-single` with 8,000+
host messages.

| Plugin | Result |
| --- | --- |
| 610-A / 610-B | works; PACE valid/full |
| Century Tube Channel Strip | works; PACE valid/full |
| Polymax | works; PACE valid/full |
| Pultec EQP-1A | works; PACE `FullActive` |
| Pultec HLF-3C | works; PACE `FullActive` |
| Pultec MEQ-5 | works; PACE `FullActive` |
| Pure Plate | works; PACE valid/full |
| Showtime 64 | works; PACE valid/full |
| Teletronix LA-2A | works; PACE valid/full |
| 1176 | works; PACE valid/full |
| Verve Essentials | works; PACE valid/full |
| Hemisphere | **no license** (`eLicenseState_NotLicensed`) |
| Oxide Tape | **not installed** in `~/.wine-slate`; UA Connect reports `Subscription Expired` |

## Licensing boundary

UADx licenses come from the UA account and iLok/PACE, not from the files. A
clean remove + re-download does **not** create an entitlement. If UA Connect
says **License Missing**, the signed-in account does not own that product, or
the license is on another UA/iLok account.

- Activate/claim the product in UA Connect first.
- Then let `uad-watch-install.sh` install the components.
- This workflow fixes extraction and prefix problems only; it is not a license
  bypass.

## Clean install on Fedora or Arch

No Windows copies are required. UA Connect downloads the VST3 and component
bundles; the watcher works around the missing extractor.

1. Install Wine, yabridgectl/yabridge, and the usual Wine dependencies.
2. Get the current **PACE License Support** and the **UA Connect** installer from UAD
   (the repo does not redistribute either).
3. Run the wizard:
   ```bash
   ./juce-wine-setup.sh --type studio \
     --installer "/path/to/UA Connect Installer.exe" \
     --license-installer "/path/to/License Support Win64.exe"
   ```

   If the current PACE package exits with code 67 or does not create
   `iloktool.exe`, use the tested **5.10.5** `License Support Win64.exe`
   fallback. See [PACE-ILOK.md](PACE-ILOK.md#known-failure-latest-installer-exits-67-on-fedora-44).
4. Sign in to UA Connect and wait for PACE to be running.
5. Click Download / Download All. The watcher installs the components.
6. Rescan VST3.

Entitlements still matter: UA Connect shows **License Missing** for products
that are not licensed. Activate UAD Spark items there first.
