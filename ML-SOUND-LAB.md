# ML Sound Lab plugins

ML Sound Lab uses its own licensing (not iLok). The split is about the **UI
renderer**, not licenses.

| Plugin | Renderer | Prefix |
| --- | --- | --- |
| MLDrums / MLDrums32 | software/GDI | `~/.wine` (system Wine) |
| Amped Roots | software/GDI | `~/.wine` (system Wine) |
| Amped Omni | Direct2D | `~/.wine-slate` (patched D2D Wine) |
| ML Wavebreaker | Direct2D | `~/.wine-slate` (patched D2D Wine) |

Rules:

- System-Wine winners (MLDrums, Amped Roots): install normally into `~/.wine`.
- Direct2D plugins (Amped Omni, Wavebreaker): install into `~/.wine-slate` and
  run the **original D2D binary** on the patched Wine. Do not apply the GDI
  software patch to these two; it stops the crash but the knobs still wiggle.
- ML Sound Lab licensing is per-plugin, not iLok, so these do not touch the
  iLok Cloud session.

## Smart wizard

The wizard can detect these names, or ask:

```bash
./juce-wine-setup.sh --type smart \
  --installer "/path/to/ML-Sound-Lab-Amped-Omni-1.0.2-Win.exe"
```

It asks two questions when unsure:

1. Does the GUI need Direct2D/patched Wine?
2. Does it use iLok/PACE (and is that Cloud)?

Non-interactive forms:

```bash
# known D2D plugin
./juce-wine-setup.sh --type smart --no-ask \
  --installer "/path/to/ML-Sound-Lab-Amped-Omni-1.0.2-Win.exe"

# force system Wine (MLDrums / Amped Roots)
./juce-wine-setup.sh --type smart --target system --no-ask \
  --installer "/path/to/ML-Sound-Lab-MLDrums-2.0-Win.exe"

# force D2D / patched Wine
./juce-wine-setup.sh --type smart --target d2d --no-ask \
  --installer "/path/to/ML-Sound-Lab-Wavebreaker-Win.exe"
```

The wizard selects the prefix and the Wine binary automatically:

- system → `~/.wine` + system Wine, GDI patch allowed
- D2D / iLok Cloud → `~/.wine-slate` + patched Wine, no GDI patch

## Moving an already-installed plugin to `~/.wine-slate`

For Amped Omni or Wavebreaker that was installed into `~/.wine`:

1. Copy the VST3 bundle/file into `~/.wine-slate` at the same relative path.
2. Restore the original D2D binary from the plugin's `.orig` backup.
3. Copy the plugin data:
   - `Program Files/ML Sound Lab/<Plugin>`
   - `ProgramData/ML Sound Lab`
   - `AppData/Roaming/ML Sound Lab/<Plugin>`
4. Rename the `~/.wine` copy to `.disabled` (both `Program Files` and
   `Program Files (x86)` copies).
5. `yabridgectl sync`.

The router sends `~/.wine-slate` to the patched Wine automatically.

## Verification

```bash
./check-ilok.sh                 # prefix/PACE sanity, if needed
yabridgectl status | grep -i -A1 'Amped Omni\|Wavebreaker'
```

A working plugin shows host/plugin messages in a test host:

```bash
YABRIDGE_DEBUG_LEVEL=1 carla-single vst3 \
  "$HOME/.vst3/yabridge/Amped Omni.vst3"
```

Verified here: Amped Omni 8,959 messages; Wavebreaker loads on patched Wine.
