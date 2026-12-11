# JUCE Wine Plugin Setup

Provision or repair a Wine prefix for **JUCE 8/9 Windows VST3 plugins** whose GUIs show up as a **white/blank box** under Wine, typically when loaded through [yabridge](https://github.com/robbert-vdh/yabridge).

## The problem

JUCE 8+ uses Direct2D for window rendering. On Windows it asks DXGI for a **composition swap chain**. Older Wine/DXVK builds don't implement `CreateSwapChainForComposition`, so the editor window is created but never painted:

```
DxgiFactory::CreateSwapChainForComposition: Not implemented
```

The result is a white plugin window even though the plugin processes audio normally.

### The fix

Use a recent **DXVK 3.x** in the prefix. Newer DXVK handles the composition swap chain and the GUI renders normally.

For older DXVK builds, this compatibility option also works:

```ini
[dxgi]
enableDummyCompositionSwapchain = True
```

This script installs/updates DXVK, applies that fallback, installs the VC++ runtime, and registers the prefix with yabridge.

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

# Retrofit an existing prefix
./setup-juce-wine-plugins.sh --prefix ~/.wine --global-env

# Create a fresh dedicated prefix
./setup-juce-wine-plugins.sh --prefix ~/.wine-plugins --create --global-env

# Also install an MSI (e.g. Eloy Drums)
./setup-juce-wine-plugins.sh --prefix ~/.wine-plugins --create \
  --install-msi "/path/to/Eloy Drums 1.2.1 Windows.msi"

# Show what would happen without changing anything
./setup-juce-wine-plugins.sh --prefix ~/.wine --dry-run
```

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
| `--global-env` | Write `DXVK_CONFIG` to `~/.config/environment.d/` |
| `--dry-run` | Print actions without changing anything |

## What it changes

- Creates a win64 prefix (only with `--create`) and sets Windows 10 mode.
- Installs `dxvk` and `vcrun2022` via winetricks.
- Writes the composition-swapchain fallback to:
  - `~/.local/share/yabridge/dxvk.conf`
  - `<prefix>/dxvk.conf`
- Optionally writes `~/.config/environment.d/90-juce-wine.conf`.
- Adds the prefix's VST3 directory to `yabridgectl` and runs `yabridgectl sync`.

## Notes and caveats

- **DXVK 3.x usually fixes this without any override.** The `dxvk.conf` entry is a harmless fallback for older DXVK.
- **Wine 10/11 + yabridge 5.1.1 release builds** can be unstable. If `yabridgectl sync` fails, use a yabridge development build or Wine 9.21.
- **Some plugins still crash** because Wine's Direct2D implementation is incomplete. Example: Drumforge **DF-Q 2** (JUCE 8.0.8) hits `d2d_device_context_DrawImage: Unhandled image` and then a page fault. That is a Wine limitation, not a prefix or DXVK configuration issue.
- This only configures the runtime. Plugin installers, licenses, and content downloads remain your responsibility.

## License

MIT
