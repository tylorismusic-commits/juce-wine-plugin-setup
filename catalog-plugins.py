#!/usr/bin/env python3
"""Build a plugin catalog from `yabridgectl status`.

Writes:
  ~/PLUGIN-CATALOG.md
  ~/plugin-catalog.csv

Status is intentionally conservative:
  WORKS (verified)  tested in this session
  WORKS (reported)  user-confirmed working
  INSTALLED         no test evidence
  BROKEN            known unusable
  REMOVED           uninstalled
"""

import csv
import os
import re
import subprocess
from collections import defaultdict

HOME = os.path.expanduser("~")
OUT_MD = os.path.join(HOME, "PLUGIN-CATALOG.md")
OUT_CSV = os.path.join(HOME, "plugin-catalog.csv")
RESULTS = os.path.join(HOME, "plugin-catalog-results.csv")


def prefix_label(prefix):
    name = os.path.basename(prefix.rstrip("/"))
    wine = "patched D2D" if name in (".wine-bsa", ".wine-slate") else "system"
    return f"{name} ({wine})"


def infer_vendor(path, name):
    first = path.split("/")[0] if "/" in path else ""
    vendor_dirs = {
        "toneboosters": "ToneBoosters",
        "slate digital": "Slate Digital",
        "soundtoys": "Soundtoys",
        "bogren digital": "Bogren Digital",
        "eventide": "Eventide",
        "ik multimedia": "IK Multimedia",
        "native instruments": "Native Instruments",
        "neural dsp": "Neural DSP",
        "valhalla dsp, llc": "Valhalla DSP",
        "fabfilter": "FabFilter",
        "kilohearts": "Kilohearts",
        "audio assault": "Audio Assault",
        "tdr": "Tokyo Dawn Labs",
        "tokyo dawn labs": "Tokyo Dawn Labs",
        "acmt": "ACMT",
        "waves": "Waves",
        "auburn sounds": "Auburn Sounds",
        "melda production": "MeldaProduction",
        "melda": "MeldaProduction",
        "uaudio": "Universal Audio (UAD)",
    }
    if first.lower() in vendor_dirs:
        return vendor_dirs[first.lower()]

    n = name.lower()
    if n.startswith("uaudio_") or n.startswith("uad "):
        return "Universal Audio (UAD)"
    rules = [
        (("black salt", "bsa", "silencer", "low control", "telos", "instinct", "mix bus", "cr-1"), "Black Salt Audio"),
        (("slate", "inf eq", "infinity eq", "inf horizon", "virtual mix", "fg-x", "metatune", "mo-tt", "virtual tape"), "Slate Digital"),
        (("soundtoys", "effectrack", "decapitator", "sie-q", "echoboy", "superplate", "devil-loc", "microshift", "filterfreak", "panman", "radiator", "primaltap", "tremolator", "crystallizer", "phasemistress", "spaceblender", "little plate"), "Soundtoys"),
        (("bogren", "ampknob", "eloy"), "Bogren Digital"),
        (("mlwave", "amped omni", "amped - roots", "amped roots", "mldrums", "ml drums"), "ML Sound Lab"),
        (("howard benson", "jst"), "JST"),
        (("honeycomb", "8k", "zenbox", "temperance", "audioloom", "moonbase"), "AudioLoom / Moonbase"),
        (("archetype", "neural dsp", "mantra"), "Neural DSP"),
        (("kontakt", "reaktor", "massive", "absynth", "fm8", "battery", "guitarrig"), "Native Instruments"),
        (("valhalla",), "Valhalla DSP"),
        (("fabfilter",), "FabFilter"),
        (("kilohearts", "khs ", "snap heap", "multipass"), "Kilohearts"),
        (("tb_",), "ToneBoosters"),
        (("eventide", "omnipressor", "quadravox"), "Eventide"),
        (("drumforge",), "Drumforge"),
        (("amplitude", "t-racks", "quad compressor", "quad image", "quad limiter", "quad saturator"), "IK Multimedia"),
        (("eiosis", "e2deesser"), "Eiosis"),
        (("vxbx", "vx-bx"), "Maciel Audio"),
        (("waves",), "Waves"),
        (("tdr ", "kotelnikov", "molotok", "nova"), "Tokyo Dawn Labs"),
    ]
    for needles, vendor in rules:
        if any(x in n for x in needles):
            return vendor
    return "Other"


def status_for(vendor, name):
    v = vendor.lower()
    n = name.lower()
    uad_ok = {
        "uaudio_610_a", "uaudio_610_b", "uaudio_century_channel_strip",
        "uaudio_polymax", "uaudio_pultec_eqp-1a", "uaudio_pultec_hlf-3c",
        "uaudio_pultec_meq-5", "uaudio_pure_plate", "uaudio_showtime_amp",
        "uaudio_teletronix_la-2a_tc", "uaudio_ua_1176", "uaudio_verve_essentials",
    }
    if n in uad_ok:
        return "WORKS (verified)", "PACE full license in ~/.wine-slate (valid/full true)."
    if n == "uaudio_hemisphere":
        return "BROKEN — no license", "PACE reports NotLicensed in ~/.wine-slate; no entitlement."
    if v.startswith("universal audio") or n.startswith("uaudio_"):
        return "BROKEN — License Missing in UA Connect", "No entitlement/activation in the signed-in UA account; legit license required."
    if v == "eventide":
        return "WORKS (verified)", "D2D; runs in ~/.wine-slate."
    if "eiosis" in n or "e2deesser" in n:
        return "WORKS (verified)", "iLok; runs in ~/.wine-slate."
    if "stl controlhub" in n or ("stl" in v and "controlhub" in n):
        return "REMOVED", "Removed after account cancellation/credentials failed."
    if any(x in n for x in ("inf eq", "infinity eq", "inf horizon")):
        return "WORKS (verified)", "Patched D2D Wine in ~/.wine-slate; iLok Cloud session required."
    if "virtual mix rack" in n:
        return "WORKS (verified)", "Old build loaded; current build should be used in ~/.wine-slate."
    if "effectrack" in n:
        return "WORKS (verified)", "Soundtoys is locally activated; tested in ~/.wine with cloud closed."
    if "howard benson vocals" in n:
        return "WORKS (verified)", "iLok Cloud; runs in ~/.wine-slate."
    if "mlwavebreaker" in n or "wavebreaker" in n:
        return "WORKS (verified)", "Patched D2D Wine in ~/.wine-slate; original D2D binary."
    if "amped omni" in n:
        return "WORKS (verified)", "Patched D2D Wine in ~/.wine-slate; original D2D binary."
    if "mldrums" in n or "ml drums" in n or "amped roots" in n or "amped - roots" in n:
        return "WORKS (reported)", "System Wine in ~/.wine."
    if "eloy" in n:
        return "WORKS (reported)", "Eloy Drums; system Wine in ~/.wine-eloy."
    if "vxbx" in n or "vx-bx" in n:
        return "WORKS (reported)", "System Wine."
    if "honeycomb" in n or ("8k" in n and "audio" in v):
        return "WORKS (reported)", "AudioLoom JUCE 8; system Wine + software patch."
    if any(x in n for x in ("silencer", "low control", "telos", "instinct", "mix bus", "cr-1", "bsaclipper")):
        return "WORKS (reported)", "BSA; patched D2D Wine in ~/.wine-bsa."
    if "ampknob" in n:
        if "800 badboy" in n:
            return "WORKS (verified)", "Tested via carla-single in ~/.wine."
        return "INSTALLED", "Not individually tested."
    if "black salt" in n or "bsa" in n:
        return "WORKS (reported)", "BSA; patched D2D Wine in ~/.wine-bsa."
    return "INSTALLED", ""


def main():
    results = {}
    if os.path.exists(RESULTS):
        for r in csv.DictReader(open(RESULTS, encoding="utf-8")):
            results[(r.get("vendor", "").lower(), r.get("plugin", "").lower())] = r

    status = subprocess.check_output(["yabridgectl", "status"], text=True)
    current = None
    plugins = {}
    for line in status.splitlines():
        m = re.match(r"^(/.*/)\s*$", line)
        if m:
            current = m.group(1)
            continue
        if " :: " not in line or not current:
            continue
        path, rest = line.strip().split(" :: ", 1)
        parts = [p.strip() for p in rest.split(",")]
        fmt = parts[0]
        arch = next((p for p in parts if "bit" in p), "")
        name = re.sub(r"\.(vst3|dll|clap)$", "", os.path.basename(path), flags=re.I)
        prefix = current.split("/drive_c")[0]
        vendor = infer_vendor(path, name)
        key = (vendor, name.lower())
        if key not in plugins:
            plugins[key] = {
                "vendor": vendor,
                "plugin": name,
                "formats": set(),
                "arch": set(),
                "prefixes": set(),
            }
        plugins[key]["formats"].add(fmt)
        if arch:
            plugins[key]["arch"].add(arch)
        plugins[key]["prefixes"].add(prefix)

    rows = []
    for item in plugins.values():
        status_text, note = status_for(item["vendor"], item["plugin"])
        tr = results.get((item["vendor"].lower(), item["plugin"].lower()))
        if status_text == "INSTALLED" and tr:
            if tr.get("test_result") == "WORKS":
                status_text = "WORKS (load-tested)"
                note = f"Headless carla load test: {tr.get('test_note', 'loaded')}; audio not audited."
            elif tr.get("test_result") == "FAILED":
                status_text = "FAILED (load test)"
                note = f"Headless carla load test: {tr.get('test_note', 'failed')}."
        rows.append({
            "vendor": item["vendor"],
            "plugin": item["plugin"],
            "formats": "+".join(sorted(item["formats"])),
            "arch": "/".join(sorted(item["arch"])),
            "prefixes": ", ".join(prefix_label(p) for p in sorted(item["prefixes"])),
            "status": status_text,
            "notes": note,
        })

    # STL ControlHub was removed, so it no longer appears in yabridgectl status.
    rows.append({
        "vendor": "STL Tones",
        "plugin": "STL ControlHub",
        "formats": "VST2",
        "arch": "64-bit",
        "prefixes": "~/.wine (removed)",
        "status": "REMOVED",
        "notes": "Removed after account cancellation/credential failures.",
    })
    rows.append({
        "vendor": "Kilohearts",
        "plugin": "Kilohearts Bundle",
        "formats": "VST2+VST3",
        "arch": "64-bit",
        "prefixes": "~/.wine (removed)",
        "status": "REMOVED",
        "notes": "Removed; modules required iLok licenses that were not installed.",
    })
    rows.append({
        "vendor": "Other",
        "plugin": "ABPL2x86",
        "formats": "VST2",
        "arch": "32-bit",
        "prefixes": "~/.wine (removed)",
        "status": "REMOVED",
        "notes": "Failed load test; 32-bit legacy. Use ABPL2 (64-bit).",
    })
    rows.append({
        "vendor": "Other",
        "plugin": "LimitedZ_v2",
        "formats": "VST2+VST3",
        "arch": "32-bit",
        "prefixes": "~/.wine (removed)",
        "status": "REMOVED",
        "notes": "Failed load test; use LimitedZ_v2_x64 (working).",
    })
    rows.append({
        "vendor": "ToneBoosters",
        "plugin": "TB_Module_v3",
        "formats": "VST2",
        "arch": "64-bit",
        "prefixes": "~/.wine (removed)",
        "status": "REMOVED",
        "notes": "Failed load test (host crash).",
    })

    rows.sort(key=lambda r: (r["vendor"].lower(), r["plugin"].lower()))

    with open(OUT_CSV, "w", newline="", encoding="utf-8") as f:
        w = csv.DictWriter(f, fieldnames=["vendor", "plugin", "formats", "arch", "prefixes", "status", "notes"])
        w.writeheader()
        w.writerows(rows)

    counts = defaultdict(int)
    for r in rows:
        counts[r["status"].split(" —")[0]] += 1

    works = [r for r in rows if r["status"].startswith("WORKS")]
    broken = [r for r in rows if r["status"].startswith(("BROKEN", "REMOVED", "FAILED"))]

    lines = []
    lines.append("# Plugin catalog\n")
    lines.append(f"Generated from `yabridgectl status` on {os.uname().nodename}.\n")
    lines.append("## Summary\n")
    verified = [r for r in works if r["status"].startswith(("WORKS (verified)", "WORKS (reported)"))]
    loadtested = [r for r in works if r["status"].startswith("WORKS (load-tested)")]
    lines.append(f"- **{len(rows)}** unique plugin entries")
    lines.append(f"- **{len(works)}** working total")
    lines.append(f"  - {len(verified)} verified / user-reported")
    lines.append(f"  - {len(loadtested)} load-tested (GUI instantiated; audio not audited)")
    lines.append(f"- **{len(broken)}** broken/removed")
    lines.append(f"- **{counts.get('INSTALLED', 0)}** installed but untested\n")
    lines.append("### Prefix legend\n")
    lines.append("| Prefix | Wine | Use |")
    lines.append("| --- | --- | --- |")
    lines.append("| `~/.wine` | system | misc, Soundtoys (local), UAD |")
    lines.append("| `~/.wine-slate` | patched D2D | Slate/JST cloud, ML Amped Omni/Wavebreaker |")
    lines.append("| `~/.wine-bsa` | patched D2D | BSA Hub/plugins |")
    lines.append("| `~/.wine-eloy` | system | Eloy/non-BSA |")
    lines.append("| `~/.wine-ni` | system | Native Instruments |\n")

    lines.append("## Working\n")
    lines.append("| Vendor | Plugin | Format | Prefix | Status / notes |")
    lines.append("| --- | --- | --- | --- | --- |")
    for r in works:
        lines.append(f"| {r['vendor']} | {r['plugin']} | {r['formats']} | {r['prefixes']} | {r['status']}{(' — ' + r['notes']) if r['notes'] else ''} |")
    lines.append("")

    lines.append("## Broken / removed\n")
    lines.append("| Vendor | Plugin | Format | Prefix | Status / notes |")
    lines.append("| --- | --- | --- | --- | --- |")
    for r in broken:
        lines.append(f"| {r['vendor']} | {r['plugin']} | {r['formats']} | {r['prefixes']} | {r['status']}{(' — ' + r['notes']) if r['notes'] else ''} |")
    lines.append("")

    lines.append("## Full catalog\n")
    lines.append("| Vendor | Plugin | Format | Prefix | Status |")
    lines.append("| --- | --- | --- | --- | --- |")
    for r in rows:
        lines.append(f"| {r['vendor']} | {r['plugin']} | {r['formats']} | {r['prefixes']} | {r['status']} |")

    with open(OUT_MD, "w", encoding="utf-8") as f:
        f.write("\n".join(lines) + "\n")

    print(f"wrote {OUT_MD}")
    print(f"wrote {OUT_CSV}")
    print(f"entries={len(rows)} works={len(works)} broken={len(broken)} untested={counts.get('INSTALLED',0)}")


if __name__ == "__main__":
    main()
