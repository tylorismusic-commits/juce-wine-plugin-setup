# BSA installers that crash (`-1073741819`)

Some BSA installers are built with **JUCE 8.0.0** and crash under Wine with:

```text
installer exited with code -1073741819
```

That is Windows `0xC0000005` (access violation) in the installer's Direct2D GUI.
Known affected versions include:

- Silencer 1.1.4
- Low Control 1.3.2
- Instinct EQ 1.0.2

Other installers (CR-1, Telos Bass) install and activate normally in the same
prefix. This means the Hub, Wine prefix, and patched Wine are working; only the
installer binary is at fault.

## Fix: patch the installer

The installers contain a JUCE renderer table. `patch-juce-software.py` switches
that installer from Direct2D to JUCE's software renderer, which does not hit the
crashing Wine path. The installed plugin is unchanged.

`bsa-auto-install.sh` automates the process:

1. Watch the Hub downloads folder.
2. Copy the failing installer before the Hub deletes it.
3. Patch the copy.
4. Run the patched installer headless in `~/.wine-bsa`.
5. Keep the original copy in `~/BSA-installers/` (the patched copy is temporary).

### Requirements

- `bsa-auto-install.sh` and `patch-juce-software.py` in the same directory
- Python 3
- The BSA Hub running in `~/.wine-bsa`

If you received the portable bundle, both files are in the bundle root.

### Steps

```bash
chmod +x bsa-auto-install.sh
./bsa-auto-install.sh
```

Then click **Install** in the Hub for each failing product. The watcher keeps
running and processes the queue until there has been no new download for 15
minutes (`BSA_IDLE_TIMEOUT`).

What you will see:

- The Hub's own attempt still reports `-1073741819`. That is expected.
- The script waits for the Hub to release the file, patches its copy, and runs
  it with the patched Wine.
- The script prints when the patched install finishes.

Then restart the Hub so it detects and activates the new product:

```bash
# close the Hub, then:
~/.local/bin/run-bsa-hub.sh

# create the Linux plugin links:
bsa-sync
# or: yabridgectl sync
```

The product should now show **Manage** with an activation check in the Hub.

### Multiple products at once

The default is multi-product mode: queue several Install clicks in the Hub and
the watcher handles each one. `--once` restores the old one-installer behavior.
The desktop **Black Salt Audio Hub** launcher starts this watcher automatically
and runs `bsa-sync` when the Hub closes.

## If the product is skipped by yabridge

yabridge uses the **first registered copy** of a plugin it finds. If an earlier
failed install left the same plugin in another prefix, yabridge may keep using
that copy.

Check the source:

```bash
readlink ~/.vst3/yabridge/PluginName.vst3/Contents/x86_64-win/PluginName.vst3
yabridgectl list
```

If it points outside `~/.wine-bsa`, disable the stale copy and resync:

```bash
# example: move the old bundle aside
mv "/path/to/old/prefix/.../PluginName.vst3" \
   "/path/to/old/prefix/.../PluginName.vst3.disabled"

rm -rf ~/.vst3/yabridge/PluginName.vst3
yabridgectl add "$HOME/.wine-bsa/drive_c/Program Files/Common Files/VST3"
yabridgectl sync
```

Do not remove an entire prefix directory from yabridgectl if it also contains
plugins you use; disable only the duplicate bundle.

## If the patch tool cannot find the renderer table

The installer may not be JUCE 8.0.x. The tool will report that it found no table
and leaves the original file untouched. In that case:

- Check the installer version in the Hub log.
- Try the normal Hub install first; if it works, no patch is needed.
- Open an issue with the installer version and the Hub log line.

## Notes

- The patch changes only the installer's renderer selection.
- The Hub's install helper is bypassed for this manual install; the Hub still
  performs activation when it rescans the prefix.
- Keep the bundle/installers private; vendor binaries are not redistributed by
  this repository.
