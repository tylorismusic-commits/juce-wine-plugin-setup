# Repair an existing install

If a plugin was installed and only later turned out to need a different fix, do
not reinstall first. Use the matching repair below.

Run the menu:

```bash
./juce-wine-setup.sh --type repair
```

or call a specific repair non-interactively:

```bash
./juce-wine-setup.sh --type repair --repair gui --plugin "/path/to/Plugin.vst3"
./juce-wine-setup.sh --type repair --repair prefix --prefix "$HOME/.wine"
./juce-wine-setup.sh --type repair --repair reaper
```

## Symptom → fix

| Symptom | Fix | Command |
| --- | --- | --- |
| GUI is blank/white, or clicks are ignored | Patch the installed JUCE 8.0.x binary in place | `--repair gui --plugin /path/Plugin.vst3` |
| Every plugin in a prefix renders badly | Repair the prefix: DXVK, browser, focus, yabridge | `--repair prefix --prefix ~/.wine` |
| BSA plugin is in `~/.wine-eloy` instead of `.wine-bsa` | Move BSA plugins/licenses to the patched prefix | `--repair bsa-move` |
| Slate Infinity EQ/GUI uses GPU and glitches | Force Slate CPU rendering | `--repair slate` |
| Plugin does not appear in REAPER | Sync yabridge and clean stale REAPER cache | `--repair reaper` |
| iLok plugin hangs before its window | Check PACE service, cloud session, licenses | `--repair ilok` |
| UAD plugin version is missing components | Re-run the UAD component watcher | `--repair uad` |
| Waves cannot access PowerShell | Rebuild/install the shim | `--repair waves` |
| Duplicate or wrong desktop launchers | Rebuild prefix-aware entries | `--repair desktop` |
| Not sure what is wrong | Run the full host/prefix doctor | `--repair diagnose` |

## Why in-place patching works

`patch-juce-software.py` changes one pointer in the JUCE renderer table inside
the installed Windows binary. It backs up the original as `.orig` and can revert
with `--revert`. No installer or license is touched.

## When a reinstall is still required

- The plugin is in the wrong **Wine build** and cannot be moved safely (UAD,
  Slate/JST with PACE state).
- The vendor installer put content or registry keys in a prefix that must stay
  together.
- A new WaveShell version needs yabridge re-registration.

Use `--type smart` with the original installer, or the vendor-specific path
(`--type uad`, `--type bsa`, `--type waves`). The repair path still fixes the
prefix and launchers around it.
