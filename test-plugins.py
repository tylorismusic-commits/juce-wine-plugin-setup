#!/usr/bin/env python3
"""Headless load-test plugins from ~/plugin-catalog.csv.

Runs carla-single on each yabridge link under an isolated Xvfb display and
records whether the plugin exchanged host messages before a timeout.

Usage:
  ./test-plugins.py [--vendor "Slate Digital,Soundtoys"] [--limit N]
                    [--timeout SECONDS] [--workers N]
"""

import argparse
import concurrent.futures
import csv
import os
import re
import signal
import subprocess
import threading
import time

HOME = os.path.expanduser("~")
CATALOG = os.path.join(HOME, "plugin-catalog.csv")
RESULTS = os.path.join(HOME, "plugin-catalog-results.csv")
LOGDIR = os.path.join("/tmp", "plugin-tests")
DISPLAY = ":99"
ROUTER = os.path.join(HOME, ".local", "bin", "wine-prefix-router")
DXVK = "dxgi.enableDummyCompositionSwapchain = True"


def start_xvfb():
    if subprocess.run(["pgrep", "-f", f"Xvfb {DISPLAY}"], capture_output=True).returncode == 0:
        return
    subprocess.Popen(["Xvfb", DISPLAY, "-screen", "0", "1280x800x24"],
                     stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    time.sleep(1)


def find_links(name):
    vst3 = []
    vst2 = []
    for root, dirs, files in os.walk(os.path.join(HOME, ".vst3", "yabridge")):
        for d in dirs:
            if d == name + ".vst3" and ".disabled" not in root:
                vst3.append(os.path.join(root, d))
    for root, dirs, files in os.walk(os.path.join(HOME, ".vst", "yabridge")):
        for f in files:
            if f == name + ".so" and ".disabled" not in root:
                vst2.append(os.path.join(root, f))
    return vst3, vst2


def slug(s):
    return re.sub(r"[^A-Za-z0-9_.-]+", "_", s)[:120]


def test_one(row, timeout):
    vendor, name = row["vendor"], row["plugin"]
    vst3, vst2 = find_links(name)
    if vst3:
        link, fmt = vst3[0], "vst3"
    elif vst2:
        link, fmt = vst2[0], "vst2"
    else:
        return {**row, "test_result": "SKIPPED", "test_msgs": "0", "test_log": "", "test_note": "no link"}
    log = os.path.join(LOGDIR, f"{slug(vendor)}__{slug(name)}.log")
    env = dict(os.environ)
    env.update({
        "DISPLAY": DISPLAY,
        "WINELOADER": ROUTER,
        "DXVK_CONFIG": DXVK,
        "WINEDEBUG": "err+all",
        "YABRIDGE_DEBUG_LEVEL": "1",
        "YABRIDGE_DEBUG_FILE": log,
    })
    cmd = ["carla-single", fmt, link]
    try:
        proc = subprocess.Popen(cmd, env=env, stdout=subprocess.DEVNULL,
                                stderr=subprocess.DEVNULL, start_new_session=True)
        try:
            proc.wait(timeout=timeout)
            code = proc.returncode
        except subprocess.TimeoutExpired:
            os.killpg(proc.pid, signal.SIGKILL)
            proc.wait()
            code = 124
    except Exception as e:
        return {**row, "test_result": "ERROR", "test_msgs": "0", "test_log": log, "test_note": str(e)[:120]}
    time.sleep(0.5)
    text = ""
    try:
        text = open(log, encoding="utf-8", errors="replace").read()
    except OSError:
        pass
    msgs = len(re.findall(r"plugin -> host|host <- plugin", text))
    fatal = bool(re.search(r"EXCEPTION_ACCESS_VIOLATION|virtual_setup_exception stack overflow|Unhandled exception", text))
    loaded = ("Preparing to load" in text) or ("yabridge host version" in text)
    if msgs > 0:
        result = "WORKS"
        note = f"{msgs} host messages"
    elif loaded and not fatal:
        result = "WORKS"
        note = f"{fmt} loaded (no VST3 message count)"
    elif fatal:
        result = "FAILED"
        note = "fatal crash in host"
    elif code == 124:
        result = "FAILED"
        note = "timeout, no host messages"
    else:
        result = "FAILED"
        note = f"no host messages (exit {code})"
    return {**row, "test_result": result, "test_msgs": str(msgs), "test_log": log, "test_note": note}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--vendor", default="", help="comma-separated vendor filter")
    ap.add_argument("--limit", type=int, default=0)
    ap.add_argument("--timeout", type=int, default=10)
    ap.add_argument("--workers", type=int, default=2)
    ap.add_argument("--retest", action="store_true")
    ap.add_argument("--failed-only", action="store_true")
    args = ap.parse_args()

    os.makedirs(LOGDIR, exist_ok=True)
    start_xvfb()

    rows = list(csv.DictReader(open(CATALOG, encoding="utf-8")))
    vendors = [v.strip().lower() for v in args.vendor.split(",") if v.strip()]
    candidates = []
    for r in rows:
        if r["status"] != "INSTALLED":
            continue
        if vendors and r["vendor"].lower() not in vendors:
            continue
        candidates.append(r)
    if args.limit:
        candidates = candidates[:args.limit]

    # Preserve earlier batches.
    existing = {}
    if os.path.exists(RESULTS):
        for r in csv.DictReader(open(RESULTS, encoding="utf-8")):
            existing[(r.get("vendor", "").lower(), r.get("plugin", "").lower())] = r

    if args.failed_only:
        candidates = [r for r in rows
                      if existing.get((r["vendor"].lower(), r["plugin"].lower()), {}).get("test_result") == "FAILED"]
    elif not args.retest:
        # Skip plugins already load-tested unless explicitly retesting.
        candidates = [r for r in candidates
                      if (r["vendor"].lower(), r["plugin"].lower()) not in existing]

    print(f"testing {len(candidates)} plugins on DISPLAY={DISPLAY} workers={args.workers} (kept {len(existing)} prior)", flush=True)
    done = 0
    lock = threading.Lock()
    results = []
    with open(RESULTS, "w", newline="", encoding="utf-8") as f:
        fields = list(rows[0].keys()) + ["test_result", "test_msgs", "test_log", "test_note"]
        w = csv.DictWriter(f, fieldnames=fields)
        w.writeheader()
        for old in existing.values():
            w.writerow({k: old.get(k, "") for k in fields})
        f.flush()

        def work(r):
            nonlocal done
            out = test_one(r, args.timeout)
            with lock:
                existing[(out["vendor"].lower(), out["plugin"].lower())] = out
                results.append(out)
                w.writerow(out)
                f.flush()
                done += 1
                print(f"[{done}/{len(candidates)}] {out['vendor']} / {out['plugin']}: {out['test_result']} ({out['test_note']})", flush=True)
            return out

        with concurrent.futures.ThreadPoolExecutor(max_workers=args.workers) as ex:
            list(ex.map(work, candidates))

    print(f"wrote {RESULTS} ({len(existing)} total)", flush=True)
    works = sum(1 for r in existing.values() if r.get("test_result") == "WORKS")
    print(f"works={works} failed={len(existing)-works}", flush=True)


if __name__ == "__main__":
    main()
