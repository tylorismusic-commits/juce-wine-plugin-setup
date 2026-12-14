# iLok / PACE plugins (Slate, JST, Soundtoys…)

iLok plugins use the same Wine build as their prefix. Cloud-licensed plugins
(Slate/JST/UAD) live in `~/.wine-slate` with the patched D2D Wine; local-only
plugins such as Soundtoys can stay in system-Wine `~/.wine`.

The two failures people hit are **not** yabridge and **not** the router:

1. the PACE licensing daemon hangs, or
2. the plugin has **no license** in the iLok account, so PACE opens a dialog
   that never finishes under Wine.

## Quick path

```bash
./juce-wine-setup.sh --type ilok \
  --license-installer "/path/to/License Support Win64.exe"
```

This installs the current PACE License Support into `~/.wine-slate`, starts the service, runs
`check-ilok.sh`, and opens iLok License Manager. Add `--ilok-cloud-open` to
offer the cloud sign-in too. `--type studio` continues into UAD afterwards.

`check-ilok.sh` automatically uses the patched Wine when `WINEPREFIX` is
`~/.wine-slate` or `~/.wine-bsa`, so it reports the same license database the
plugins use.

## First check the filesystem attributes

A Wine prefix on Linux can be made **append-only** by a backup/protection tool.
That still lets apps create files, but it blocks deletes and renames. PACE has
to rename its database and preference files, so it hangs. Installers also fail
to clean up, which looks like a broken install.

Check the prefix:

```bash
lsattr -d "$HOME/.wine/drive_c/users/$USER/AppData/Local"
```

A normal line ends in `e`. If you see `a` or `i` in the first column:

```text
-----a--------e------- .../AppData/Local
```

clear it (needs root):

```bash
sudo chattr -a "$HOME/.wine/drive_c/users/$USER/AppData/Local"
```

An **immutable** (`i`) attribute needs `sudo chattr -i` instead. Then remove
the leftover empty `Apple*` folders and repair PACE. This was the difference
between the healthy `~/.wine-ni` prefix and the broken `~/.wine` prefix.

Both look identical in the yabridge log:

```text
Preparing to load VST3 plugin at '...'
```

and then nothing. The plugin window never appears.

## First: check what you actually own

Run this in the prefix that contains the plugin:

```bash
WINEPREFIX="$HOME/.wine" wine \
  "C:\\Program Files (x86)\\iLok License Manager\\iloktool.exe" auths
```

Look for the product name. If it is not in the list, the plugin is not
activated for this machine/iLok account and **cannot** load. Activate it in
iLok License Manager, or attach the iLok that holds it. A missing license is
not a Wine bug.

`iloktool list` shows attached iLok dongles. `No attached iLoks found` is
normal if you use machine activations.

## Tested stack

- PACE **License Support 5.10.5** (tested; try the current build only if it installs)
- system Wine
- iLok License Manager opened once after the install

PACE 5.10.1 hangs under Wine 11.23. 5.10.5 starts and serves licenses. The
wizard does not require a specific installer version, but the **current**
package is not always usable under Wine.

### Known failure: latest installer exits 67 on Fedora 44

A Fedora 44 KDE / Wine 11.20 report showed:

```text
step: installer: LicenseSupport.exe
prefix: ~/.wine-slate
system wine: wine-11.20 (Staging)
patched wine: wine-11.0-1428-g72a2955fc3
exit: 67
```

PACE never created `iloktool.exe`. If the newest package does this, use the
tested **PACE License Support 5.10.5** package and choose its
**`License Support Win64.exe`** entry. Do not point the wizard at
`LicenseSupport.exe` from the newer package, and do not use the MSI.

```bash
./juce-wine-setup.sh --type ilok \
  --license-installer "/path/to/License Support Win64.exe"
```

If the package folder has several `.exe` files, the wizard lists them; choose
`License Support Win64.exe`, not the drivers-only/cleanup/diagnostic helpers.

## Install License Support reproducibly

Use the vendor `License Support Win64.exe` (the **setup.exe**, not the MSI).
The MSI refuses to run directly (`STANDARD_USE_SETUPEXE`).

If the setup says **Install Failed** early, it is the bundled Bonjour
prerequisite, not PACE. An equal/newer Bonjour is already installed and the
bootstrapper treats that as an error. Remove Bonjour first, using its cached
MSI:

```bash
BMSI="$HOME/.wine/drive_c/ProgramData/Apple/Installer Cache/Bonjour 3.1.0.1/Bonjour64.msi"
WINEPREFIX="$HOME/.wine" wine msiexec /x "$BMSI" /qn
```

Then run the installer and click through the wizard:

```bash
WINEPREFIX="$HOME/.wine" wine "/path/to/License Support Win64.exe"
```

Do **not** delete `C:\Program Files\Bonjour` after this. PACE wants it.

### Direct MSI is not an option

`msiexec /i "PACE License Support Win64.msi"` fails with:

```text
This installation cannot be run by directly launching the MSI package.
You must run setup.exe.
```

## Repair the license database

On first launch after an install, iLok License Manager shows
**Operation in progress** and rebuilds the local machine bindings. If
`iloktool auths` says:

```text
eInvalidDatabaseMachineBindings: A location database needs updating.
Launch the ILok License Manager app, which will automatically fix your database.
```

open iLok License Manager in the same prefix and let that operation finish.
Then confirm:

```bash
WINEPREFIX="$HOME/.wine" wine \
  "C:\\Program Files (x86)\\iLok License Manager\\iloktool.exe" auths
```

You should see your AuthChains.

## One cloud session per machine

iLok Cloud allows **one open session per machine**. Opening it in one prefix
closes it in another. Put every cloud-licensed plugin in the prefix that holds
the session:

- `~/.wine-slate` — Slate Digital + JST (cloud), Eiosis E2Deesser (iLok), UAD/UA Connect, patched D2D Wine
- `~/.wine` — Soundtoys (local activation), other plugins

Soundtoys works with the cloud session closed because it is machine-activated.
Slate/JST do not. See [SLATE.md](SLATE.md) for the `.wine-slate` setup.

## iLok Cloud licenses

Cloud licenses (commonly Slate Digital and JST) are **not** in `auths` until the
machine has an open iLok Cloud session. The plugin will hang while PACE waits
for the cloud authorization.

Check and open it from the same prefix:

```bash
WINEPREFIX="$HOME/.wine" wine \
  "C:\\Program Files (x86)\\iLok License Manager\\iloktool.exe" cloud --status

# Opens the session for this machine. Run it yourself; it takes your account.
WINEPREFIX="$HOME/.wine" wine \
  "C:\\Program Files (x86)\\iLok License Manager\\iloktool.exe" cloud --open \
  --account 'YOUR_ILOK_ID' --password 'YOUR_PASSWORD'

WINEPREFIX="$HOME/.wine" wine \
  "C:\\Program Files (x86)\\iLok License Manager\\iloktool.exe" auths |
  grep -iE 'slate|howard|benson|jst'
```

`cloud --status` must say `Open` before the plugin is loaded. Restarting the
prefix closes the session, so reopen it after any `wineserver -k` or prefix
restart. `wine-plugin-warmup.sh` can do this at login after you save the account:

```bash
./install-wine-warmup.sh --ilok-account YOUR_ILOK_ID
```

`cloud --status` must say `Open` before the plugin is loaded. The iLok License
Manager GUI does the same thing (Cloud tab / Open Cloud Session). A closed
session plus a cloud license is the most common cause of a Slate/JST hang.

The plugin host does not need a special environment: yabridge sets
`WINEPREFIX` per plugin, so a Slate plugin in `~/.wine` reaches the same
`LDSvc.exe` and the same cloud session as `iloktool`.

## Verify with a licensed plugin before blaming Wine

If a licensed plugin loads but another does not, compare the license list.
Soundtoys EffectRack is a good smoke test. Unlicensed Slate/JST products will
hang at load even when PACE itself is healthy.

## Slate Digital specifically

See **[SLATE.md](SLATE.md)** for the working installer path and current builds.
The short version: update to the 2026 builds; the 2025 Infinity builds crash.


Slate Digital is an outlier. With iLok Cloud open and the license present,
JST and Soundtoys load, but the 2025 Slate plugin builds crash in their
protected DLL:

```text
err:virtual:virtual_setup_exception stack overflow ...
fixme:unwind:eval_expression unhandled opcode ...
```

Slate also has its own **Slate Digital Connect** app. Version 1.29.1 starts but
shows:

> We could not load the application. Please check your internet connection…

That is a **401 Unauthorized**, not a network failure. Signing into iLok is not
enough; Slate Connect needs its own Complete Access login.

1. Open Slate Digital Connect in the same prefix.
2. Click **Sign in** (top right) and complete the browser login.
3. Let it finish the update it starts downloading.
4. Update the plugins from Complete Access if Connect offers it, or use the
   offline installers at <https://app.completeaccess.audio/installers>.
5. Load the updated plugin with REAPER closed, then rescan.

If the updated build still hits the `unwind`/stack-overflow crash, that is a
Wine incompatibility in Slate's protection layer, not licensing. At that point
the options are a different Wine build (for example the patched Wine in an
isolated prefix) or Windows. JST/Soundtoys do not have this problem.

## Known Wine limitation

PACE's machine bindings are not fully stable across Wine prefix restarts.
The daemon can log:

```text
Machine bindings strong/weak match was NOT found for v3 algorithm.
Strong matches: 0; Weak matches: 3
```

and then wait instead of failing cleanly. Workaround:

- keep iLok License Manager running, or
- open it once after logging in / after restarting the prefix so it repairs the
  bindings before loading the plugin.

This is a PACE/Wine limitation, not something yabridge or the router can fix.

### Bonjour / iLok Cloud

Wine stubs the Winsock namespace registration Bonjour needs, so iLok Cloud and
floating-license discovery are unreliable. Local machine licenses still work.
If the PACE log says:

```text
The floating license client preferences indicate that Bonjour discovery should
be used, but Bonjour is either disabled or not installed.
```

keep Bonjour installed, but do not rely on iLok Cloud under Wine.

## The router must never touch `~/.wine`

`wine-prefix-router` routes only `~/.wine-bsa` to the patched Wine. Earlier it
could route a BSA plugin path while `WINEPREFIX` was unset, which made the
patched Wine fall back to `~/.wine` and start a second `services.exe` plus a
second PACE service. That is what caused the confusing iLok hangs in `~/.wine`.

The router now forces:

```sh
WINEPREFIX="$HOME/.wine-bsa"
```

whenever it uses the patched Wine. Do not remove that guard.

Clean up an already-contaminated prefix with:

```bash
# close the DAW first
WINEPREFIX="$HOME/.wine" wineserver -k
WINEPREFIX="$HOME/.wine" wineboot -u
```

`./check-ilok.sh` reports stray patched-Wine services and duplicate PACE
daemons.

## Prefix layout guidance (`.wine-ni` model)

Keep one prefix per vendor line, and only one Wine build per prefix:

| Prefix | Wine | Contents |
| --- | --- | --- |
| `~/.wine` | system | misc / iLok |
| `~/.wine-ni` | ni-wine | Native Instruments / Kontakt 8 |
| `~/.wine-eloy` | system | Eloy / AudioLoom / Eventide / non-BSA |
| `~/.wine-bsa` | patched | BSA Hub + BSA plugins only |
| `~/.wine-slate` | patched | Slate/JST cloud, UAD, Eventide, Eiosis |

`~/.wine-ni` stays healthy because it is isolated and never sees the patched
Wine. The BSA prefix must stay equally isolated. The wizard may create/update
`~/.wine-bsa`; it must not modify `~/.wine`, `~/.wine-ni`, or `~/.wine-eloy`.

If you prefer to keep iLok separate, create `~/.wine-ilok` with system Wine and
put the iLok plugins + License Manager there. Add its VST3 directory to
yabridgectl:

```bash
yabridgectl add "$HOME/.wine-ilok/drive_c/Program Files/Common Files/VST3"
yabridgectl sync
```
