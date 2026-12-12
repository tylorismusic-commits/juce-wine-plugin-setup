# BSA installers that crash (`-1073741819`)

Some BSA installers are built with **JUCE 8.0.0** and crash under Wine with:

```text
installer exited with code -1073741819
```

That is Windows `0xC0000005` (access violation) in the installer's Direct2D GUI.
It affects, for example:

- Silencer 1.1.4
- Low Control 1.3.2
- Instinct EQ 1.0.2

Other installers (CR-1, Telos Bass) install and activate normally in the same
prefix, so this is not a Hub/Wine-routing problem.

## Workaround: patch the installer

`bsa-auto-install.sh` watches the Hub downloads, copies the installer, patches
its JUCE D2D renderer to the software renderer, and runs it with `--headless` in
`~/.wine-bsa`.

```bash
# keep this next to bsa-auto-install.sh
./patch-juce-software.py --help

./bsa-auto-install.sh
```

Then click **Install** in the Hub for the failing product.

- The Hub's own attempt still fails; that is expected.
- The script waits for the Hub to release the file, patches the saved copy,
  installs it headless, and reports success.
- Restart the Hub so it detects the product and auto-activates it.
- Run `bsa-sync` (or `yabridgectl sync`).

## Verified

- Silencer 1.1.4 — installed, activated, GUI opens
- Low Control 1.3.2 — installed, activated

The patched installer and original are saved under `~/BSA-installers/`.

## Notes

- The patch changes only the installer's renderer selection; the installed
  plugin is untouched.
- If the installer is not JUCE 8.0.x, the patch tool reports that it did not
  find the renderer table and leaves the original file.
- The Hub's install helper is bypassed for this manual install; the Hub still
  performs activation when it rescans the prefix.
