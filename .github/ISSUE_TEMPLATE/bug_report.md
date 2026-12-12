---
name: Setup bug report
about: The wizard or a helper script failed
title: "[setup] "
labels: bug
---

## What happened?

What were you trying to install or do?

## Report file

The wizard writes a report automatically:

```text
~/.local/state/juce-wine-setup/reports/latest-report.txt
```

Please attach that file to this issue. It contains distro, Wine/yabridge
versions, prefixes, services and recent logs. It does not contain passwords or
license data.

If you cannot attach a file, paste the last 40 lines of the report.

## Command

Paste the command you ran, for example:

```bash
sh juce-wine-setup.sh --type studio
```

## Installer

Which vendor installer were you using? A version number is helpful, but do not
attach the installer itself.
