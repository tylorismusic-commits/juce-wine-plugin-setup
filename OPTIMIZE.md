# Faster plugin loading

Windows plugin GUIs under Wine are slow on the **first** load for three
separate reasons. Fixing all three is what turns a 1–2 minute first open into a
few seconds.

## 1. Cold Wine services

Every prefix has its own `wineserver`, and PACE / UA Helper services start on
demand. After a reboot the first plugin pays for all of that.

`wine-plugin-warmup.sh` starts the Wine servers and licensing services at login,
then reads the WebView2/plugin files into the page cache at low priority. It
does **not** open a plugin GUI or a project.

```bash
./install-wine-warmup.sh
```

Installs `~/.local/bin/wine-plugin-warmup.sh` and a systemd user service:

```text
~/.config/systemd/user/wine-plugin-warmup.service
```

Log:

```bash
tail -30 ~/.local/state/wine-plugin-warmup.log
```

### iLok Cloud after a reboot

Restarting a Wine prefix closes the iLok Cloud session. Slate/JST then scan but
never see their licenses. The warm-up can reopen it at login using the password
iLok saved after the first successful open:

```bash
./install-wine-warmup.sh --ilok-account YOUR_ILOK_ID
```

This writes `~/.config/wine-plugin-setup/ilok-cloud-account`. The warm-up runs
`iloktool cloud --open --account <id>` only when `cloud --status` says `Closed`.

To do it manually:

```bash
WINEPREFIX="$HOME/.wine-slate"   "$HOME/.local/share/wine-d2d1-dcomp/bin/wine"   "C:\\Program Files (x86)\\iLok License Manager\\iloktool.exe"   cloud --open --account YOUR_ILOK_ID
```

## 2. One Wine host per plugin

yabridge normally starts a separate Wine host for every plugin instance. UAD,
BSA and Canvas Audio then each pay the full Wine/.NET/WebView2 startup cost
again.

`install-yabridge-groups.sh` puts each family in one host:

```bash
./install-yabridge-groups.sh
```

Groups written to `~/.vst3/yabridge/yabridge.toml`:

| Group | Plugins |
| --- | --- |
| `uad` | `uaudio_*` |
| `bsa` | `Black Salt Audio - *`, `BSAClipper`, `Low Control`, `Silencer` |
| `canvas` | `Canvas Audio - *` |

Trade-off: plugins in a group are no longer sandboxed from each other. If one
crashes, the others in that group go down too. Undo at any time:

```bash
./install-yabridge-groups.sh --remove
```

Add `--eventide` if you also want the 38 Eventide plugins in one host.

## 3. Large font sets

Wine prefixes can collect hundreds of megabytes of CJK fonts. Every plugin that
enumerates fonts pays for them. `slim-wine-fonts.sh` moves the large CJK sets to
a backup and keeps the Latin fonts:

```bash
./slim-wine-fonts.sh --prefix ~/.wine-eloy
```

Restore:

```bash
./slim-wine-fonts.sh --prefix ~/.wine-eloy --restore
```

Backup: `~/.local/share/plugin-disabled/wine-fonts/<prefix>/`

On this machine this moved 24 files / 256 MB and left the Latin UI fonts alone.

## 4. REAPER environment

The REAPER launcher now sets:

```sh
WINEDEBUG=-all
YABRIDGE_DEBUG_LEVEL=0
DXVK_STATE_CACHE=1
DXVK_STATE_CACHE_PATH=$HOME/.cache/dxvk
```

Wine debug logging can dominate startup when a host writes thousands of fixme
lines. Override `WINEDEBUG` or `YABRIDGE_DEBUG_LEVEL` when you need logs.

## 5. Stale REAPER company entries

REAPER keeps every plugin it has ever scanned in
`~/.config/REAPER/reaper-vstplugins64.ini`. Uninstalled vendors stay in the FX
browser as empty company folders.

```bash
python3 clean-reaper-plugin-cache.py --dry-run   # preview
python3 clean-reaper-plugin-cache.py             # requires REAPER closed
```

It matches cache keys against the actual files in your VST paths, backs up the
cache, and removes only entries whose plugin no longer exists. Start REAPER
afterwards; the empty company folders are gone.

On this machine it removed **135** stale entries, mostly Kilohearts VST3,
old Cockos ReaPlugs, STL Tones, DISTRHO and ndc Plugs. The two Kilohearts VST2
plugins that are still installed (Disperser, Faturator) correctly remain.

## One command

```bash
./juce-wine-setup.sh --type optimize
```

Runs the warm-up install, font slimming, yabridge groups and the REAPER cache
cleanup. If REAPER is open it skips the cache edit and prints the command to run
after closing it.

## What to expect

- First plugin after login: much faster (services already up, files cached).
- Several UAD/BSA/Canvas plugins in one project: one host per family instead of
  one per plugin, so the 2nd…Nth plugin no longer repeats Wine startup.
- Plugin browser: no empty company folders for uninstalled products.
- The very first load after installing a brand-new plugin can still take longer;
  that is the plugin's own first-run initialization.

## Rollback

```bash
./install-yabridge-groups.sh --remove
./slim-wine-fonts.sh --prefix ~/.wine-eloy --restore
systemctl --user disable --now wine-plugin-warmup.service
```

The cache cleaner keeps timestamped backups next to the cache file.
