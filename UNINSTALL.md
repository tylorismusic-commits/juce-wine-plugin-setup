# Uninstall helper (Waves example)

The safe uninstall order is:

1. **Deactivate licenses in the vendor app.**
2. Stop the vendor processes.
3. Remove the Wine prefix.
4. Remove yabridge links.
5. Remove desktop launchers, icons and menu entries.
6. Clean the DAW plug-in cache.
7. Delete the backup once you are sure.

Never delete a prefix first if the vendor uses device-based licenses. The
license stays attached to a device that no longer exists, and some vendors only
allow a limited number of recoveries.

## Waves

```bash
./uninstall-waves.sh --dry-run   # show exactly what will change
./uninstall-waves.sh             # deactivate prompt, then move to backup
./uninstall-waves.sh --purge     # delete everything
```

The helper:

- opens Waves Central and waits for you to **Licenses → Connected Devices →
  Deactivate**
- lists remaining license files from `wle licenses`
- stops the `~/.wine-waves` prefix only
- removes the Waves VST3 path from `yabridgectl`
- removes `WaveShell` links
- removes the Waves launcher, desktop entry, icons and menu entry
- cleans stale REAPER VST cache entries when REAPER is closed
- moves the prefix to `~/.local/share/plugin-disabled/waves-uninstall-…`
  unless you use `--purge`

If the old computer is gone and you already recovered the licenses to this
device, deactivate this device in Waves Central before uninstalling too. A
license should not be left pointing at a deleted prefix.

`--force` skips the deactivation prompt. Only use it after you have deactivated
the device or intentionally want to discard the licenses.

## Applying the pattern to another vendor

Copy `uninstall-waves.sh` and change:

| Waves piece | Replace with |
| --- | --- |
| `~/.wine-waves` | that vendor’s prefix |
| Waves Central launcher | vendor’s license/app launcher |
| `wle licenses` check | vendor’s license list or a manual confirmation |
| `WaveShell` links | that vendor’s VST/VST3 names |
| `waves-central.desktop` / icons | that vendor’s desktop entries |
| REAPER cache cleanup | same `clean-reaper-plugin-cache.py` |

Keep the deactivate-before-delete rule for iLok/PACE, Waves, Slate, UAD and any
other device-locked product.
