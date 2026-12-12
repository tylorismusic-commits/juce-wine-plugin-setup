# UAD (UA Connect + PACE)

UADx plugins get their license from **UA Connect → PACE**. The working prefix
here is **`~/.wine-slate`** (the patched Wine used by Slate/Eventide), not
`~/.wine`. UA Connect under `~/.wine-slate` exposed 12 licensed plugins; the
same account under `~/.wine` only showed Pultec.

## What has to be running

- UA Connect, signed in.
- PACE (`PaceLicenseDServices`) in the **same prefix** as the plugins.
- The plugin and UA Connect in **`~/.wine-slate`**.

Check UA Connect's cloud-helper log for:

```text
SetPaceInstallErrorCode - success
OnPaceVersionChanged - installed 'yes', running 'yes', version '5.10.5'
OpenAuthenticatedSession: success
```

If PACE is not running, UA Connect logs `auth.pace_not_running` and license
sync fails.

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
./uad-watch-install.sh
```

Then click **Download** / **Download All** in UA Connect. The watcher captures
each `.tgz` before UA Connect deletes it and installs the VST3 and components
automatically. It also runs `yabridgectl sync` when it exits (30 minute limit).

The `--type uad` wizard starts this watcher and opens UA Connect for you.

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

`uad-install-captured.sh` now removes an existing VST3 before copying, so
re-running it cannot create nested bundles.

## Why some plugins still say License Missing

A clean remove + re-download of the 610 collection did **not** change its
License Missing state, and `~/.wine-slate` has no UAD auths either. The license
is not in either PACE/iLok database, so moving prefixes cannot fix it.

- `~/.wine` PACE has the Pultec license (activated through UA Connect).
- `.wine-slate` has 47 auths but none UAD.
- "Free" UAD plugins still need to be claimed/activated on the UA account that
  owns them. `Manage License` only reports the iLok/ILM activation message when
  there is no entitlement.

Once the entitlement appears in UA Connect, `uad-watch-install.sh` handles the
download/components.

## Status

| Plugin | Result |
| --- | --- |
| Pultec EQP-1A | works; PACE `FullActive` |
| Pultec HLF-3C | works; PACE `FullActive` |
| Pultec MEQ-5 | license `FullActive`; UI bundle is inside the VST3 |
| Other UAD plugins | UA Connect reports **License Missing** for the perpetual ones; no download until the license/entitlement is present |

UAD Spark items (Pultec collection, Showtime) show **Activate License** in UA
Connect. Activate the entitlement, then use the capture/extract flow above.

This is component installation, not a license bypass. Plugins whose UA Connect
page says **License Missing** still need the corresponding license.


## Clean install from UAD (Fedora or Arch)

No Windows copies are required. UA Connect downloads the VST3 and component
bundles; the capture/extract step just works around the missing extractor.

1. Install Wine, yabridgectl/yabridge, and the usual Wine deps.
2. Get **License Support 5.10.5** and the **UA Connect** installer from UAD
   (the repo does not redistribute either).
3. Run the wizard:
   ```bash
   ./juce-wine-setup.sh --type uad \\
     --installer "/path/to/UA Connect Installer.exe" \\
     --license-installer "/path/to/License Support Win64.exe"
   ```
4. Sign in to UA Connect, wait for PACE (`PaceLicenseDServices`) to be running.
5. Capture + install the components:
   ```bash
   uad-capture.sh
   # click Download / Download All in UA Connect
   # Ctrl+C
   uad-install-captured.sh
   ```
6. Rescan VST3.

The same scripts work on Fedora. `uad-capture.sh` and
`uad-install-captured.sh` use `WINEPREFIX` (default `~/.wine`), so they follow
the prefix you installed UA Connect into.

Entitlements still matter: UA Connect shows **License Missing** for products
that are not licensed. Activate UAD Spark items there first; this workflow only
fixes the component install/extraction, not licensing.
