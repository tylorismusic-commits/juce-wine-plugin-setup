# JUCE Wine Plugin Setup

Provision or repair a Wine prefix for **JUCE 8/9 Windows VST3 plugins** whose GUIs show up as a **white/blank box** under Wine, typically when loaded through [yabridge](https://github.com/robbert-vdh/yabridge).

## The problem

JUCE 8+ uses Direct2D for window rendering. On Windows it asks DXGI for a **composition swap chain**. Wine/DXVK may not implement `CreateSwapChainForComposition`, so the editor window is created but never painted:

```
DxgiFactory::CreateSwapChainForComposition: Not implemented
```

The result is a white plugin window even though the plugin processes audio normally.

## The fix

Older JUCE 8.x builds need this DXVK override:

```
DXVK_CONFIG="dxgi.enableDummyCompositionSwapchain = True"
```

**It must be in the DAW's environment**, because the DAW passes it to every yabridge host it launches. A `dxvk.conf` placed next to `yabridge-host.exe` is *not* reliably read — verified with Zenbox (JUCE 8.0.12) and Drumforge (JUCE 8.0.8), which stay white that way.

This script installs/updates DXVK, installs the VC++ runtime, writes the environment variable, and registers the prefix with yabridge. It can also create a REAPER launcher that exports the variable.

## Requirements

- Linux (tested on Arch; written for Fedora as well)
- Wine (Wine 11.x tested)
- [yabridge](https://github.com/robbert-vdh/yabridge) + `yabridgectl`
- `winetricks`, `cabextract`, `p7zip`

Fedora example:

```bash
sudo dnf install wine winetricks cabextract p7zip

# One way to get yabridge/yabridgectl on Fedora:
sudo dnf copr enable patrickl/wine-tkg
sudo dnf install yabridge yabridgectl
```

## Usage

```bash
chmod +x setup-juce-wine-plugins.sh

# Retrofit an existing prefix, and add a REAPER launcher
./setup-juce-wine-plugins.sh --prefix ~/.wine --reaper

# Create a fresh dedicated prefix
./setup-juce-wine-plugins.sh --prefix ~/.wine-plugins --create --reaper

# Also install an MSI (e.g. Eloy Drums)
./setup-juce-wine-plugins.sh --prefix ~/.wine-plugins --create --reaper \
  --install-msi "/path/to/Eloy Drums 1.2.1 Windows.msi"

# Show what would happen without changing anything
./setup-juce-wine-plugins.sh --prefix ~/.wine --dry-run
```

After running, **restart the DAW** (or log out/in). Then rescan VST3 plugins; yabridge plugins live in `~/.vst3/yabridge`.

Run `./setup-juce-wine-plugins.sh --help` for all options.

### Options

| Option | Description |
| --- | --- |
| `--prefix PATH` | Wine prefix to create or repair (required) |
| `--create` | Create the prefix if it does not exist (win64) |
| `--install-msi FILE` | Install an MSI into the prefix |
| `--plugin-dir DIR` | VST3 directory to register instead of the prefix default |
| `--no-dxvk` | Skip `winetricks dxvk` |
| `--fonts` | Also install core fonts |
| `--no-yabridge` | Do not add/sync with `yabridgectl` |
| `--no-global-env` | Do not write `~/.config/environment.d/90-juce-wine.conf` |
| `--reaper` | Create `~/.local/bin/reaper` and a desktop entry that export the fix |
| `--reaper-bin PATH` | REAPER binary for `--reaper` (default `/usr/lib/REAPER/reaper`) |
| `--dry-run` | Print actions without changing anything |

## What it changes

- Creates a win64 prefix (only with `--create`) and sets Windows 10 mode.
- Installs `dxvk` and `vcrun2022` via winetricks.
- Writes `DXVK_CONFIG` to `~/.config/environment.d/90-juce-wine.conf`.
- With `--reaper`, writes:
  - `~/.local/bin/reaper` (exports `DXVK_CONFIG`, then execs REAPER)
  - `~/.local/share/applications/cockos-reaper.desktop` (menu entry using the wrapper)
- Adds the prefix's VST3 directory to `yabridgectl` and runs `yabridgectl sync`.

## Notes and caveats

- **JUCE versions differ.** Eloy Drums (JUCE 9.0.1) renders under Wine without the override; Zenbox (8.0.12) and Drumforge (8.0.8) need it.
- **Wine 10/11 + yabridge 5.1.1 release builds** can be unstable. If `yabridgectl sync` fails, use a yabridge development build or Wine 9.21.
- **Some plugins still crash** because Wine's Direct2D implementation is incomplete. Example: Drumforge **DF-Q 2** (JUCE 8.0.8) hits `d2d_device_context_DrawImage: Unhandled image` and then a page fault. That is a Wine limitation, not a prefix or DXVK configuration issue.
- This only configures the runtime. Plugin installers, licenses, and content downloads remain your responsibility.

## License

MIT
