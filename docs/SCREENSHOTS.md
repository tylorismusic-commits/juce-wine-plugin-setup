# Screenshots

All examples are from the working setup described in this repo: BSA Hub in
`~/.wine-bsa` under the patched Wine, BSA plugins loaded through yabridge, and
Eloy/Zenbox on system Wine in `~/.wine-eloy`.

## The whole studio in REAPER

![REAPER with UAD 1176, GGD One Kit Wonder and BSA Clipper](screenshots/reaper-studio-stack.png)

One REAPER 7.86 session with three plugin lines loaded at once:

- **UADx 1176 FET Compressor** from `~/.wine-slate` (patched Wine + PACE)
- **GGD One Kit Wonder: The Downbeat** from `~/.wine` (system Wine)
- **BSA Clipper** from `~/.wine-bsa` (patched Wine + BSA Hub)

The mixer at the bottom shows each plugin on its own track. This is the setup
the wizard and the prefix table are designed to produce.

## Hub — library, installs, activation

![BSA Hub library](screenshots/hub.png)

The Hub runs as a normal Avalonia window (not a white box). Mix Bus, Clipper,
and CR-1 show **Manage** with activation checks.

![Hub installing CR-1](screenshots/hub-install.png)

Hub-driven installs run in the same patched-Wine prefix, so the JUCE installers
do not crash.

## BSA CR-1

![CR-1 GUI](screenshots/cr-1.png)

CR-1 1.1.0, installed and activated through the Hub, editor fully rendered.

## BSA Mix Bus

![Mix Bus GUI](screenshots/mix-bus.png)

Mix Bus 1.0.8 under the d2d1/dcomp-patched Wine. No glitching, no close on open.

## BSA Clipper

![Clipper GUI](screenshots/clipper.png)

Clipper 1.2.4. On stock Wine this crashed before the window appeared.

## Canvas Audio Honeycomb

![Honeycomb Bass OD](screenshots/honeycomb.png)

Honeycomb 1.0.9 (JUCE 8.0.12) after the wizard's software-renderer patch and
Audioloom activation. Both the activation flow and the main UI work.

## Canvas Audio 8K

![8K](screenshots/8k.png)

8K 1.0.12 (JUCE 8.0.12), installed by the guided wizard, auto-patched,
activated, and running.

## Canvas Audio Zenbox (JUCE 8 software patch)

![Zenbox GUI](screenshots/zenbox.png)

Zenbox on system Wine with the software-renderer patch; shows the per-plugin
patch still works alongside the BSA prefix.

## Fresh prefix — bundle sign-in test

![Fresh prefix Hub sign-in](screenshots/fedora-signin.png)

The portable bundle's Hub installed into a clean prefix. The Hub renders and
shows the browser sign-in flow; the Fedora installer also sets up the Linux
browser redirect.

---

Screenshots were cropped to remove the account email from the Hub status bar.
