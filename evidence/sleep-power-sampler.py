#!/usr/bin/env python3
"""Passive battery/S0ix sampler — uses ONLY ioreg reads, never pmset, never initiates sleep.

Writes one JSON object per line to the output file every 60 s (wall-clock aligned).
Reads AppleSmartBattery ExternalConnected so AC/DC transitions are captured to within 1 min.
Stops automatically after 18 hours (or on SIGTERM).
"""
import json
import os
import re
import signal
import subprocess
import sys
import time
from datetime import datetime

OUT = sys.argv[1] if len(sys.argv) > 1 else "evidence/sleep-power-2027-01-01.jsonl"
DURATION_S = 18 * 3600
INTERVAL_S = 60
running = True


def stop(signum, frame):
    global running
    running = False


signal.signal(signal.SIGTERM, stop)
signal.signal(signal.SIGINT, stop)


def ioreg_text(args):
    p = subprocess.run(args, capture_output=True, text=True, timeout=15)
    return p.stdout


def grab_int(text, key):
    m = re.search(r'"%s"\s*=\s*(-?\d+)' % re.escape(key), text)
    return int(m.group(1)) if m else None


def grab_bool(text, key):
    m = re.search(r'"%s"\s*=\s*(Yes|No)' % re.escape(key), text)
    if not m:
        return None
    return m.group(1) == "Yes"


def grab_str(text, key):
    m = re.search(r'"%s"\s*=\s*"([^"]*)"' % re.escape(key), text)
    return m.group(1) if m else None


def sample_once():
    batt = ioreg_text(["ioreg", "-n", "AppleSmartBattery", "-l", "-w0"])
    s0 = ioreg_text(["ioreg", "-r", "-c", "S0ixStandby", "-l", "-w0"])
    mah = grab_int(batt, "AppleRawCurrentCapacity")
    if mah is None:
        mah = grab_int(batt, "CurrentCapacity")
    mx = grab_int(batt, "AppleRawMaxCapacity")
    if mx is None:
        mx = grab_int(batt, "MaxCapacity")
    row = {
        "ts": time.time(),
        "iso": datetime.now().strftime("%Y-%m-%d %H:%M:%S"),
        "mono_s": round(time.monotonic(), 3),
        "ac": grab_bool(batt, "ExternalConnected"),
        "charging": grab_bool(batt, "IsCharging"),
        "mah": mah,
        "max_mah": mx,
        "mv": grab_int(batt, "Voltage"),
        "amperage": grab_int(batt, "Amperage"),
        "sleep_count": grab_int(s0, "Sleep count"),
        "last_sleep_type": grab_int(s0, "Last sleep type"),
        "last_wake_source": grab_str(s0, "Last wake source"),
    }
    return row


def main():
    t_start = time.time()
    next_tick = (int(t_start // INTERVAL_S) + 1) * INTERVAL_S
    with open(OUT, "a", buffering=1) as f:
        f.write(json.dumps({"event": "sampler_start", "ts": t_start,
                            "iso": datetime.now().isoformat(), "pid": os.getpid()}) + "\n")
        while running and (time.time() - t_start) < DURATION_S:
            now = time.time()
            if now < next_tick:
                time.sleep(min(2.0, next_tick - now))
                continue
            next_tick = max(next_tick + INTERVAL_S, time.time())
            try:
                f.write(json.dumps(sample_once()) + "\n")
            except Exception as e:
                f.write(json.dumps({"event": "sample_error", "ts": time.time(), "err": str(e)}) + "\n")
        f.write(json.dumps({"event": "sampler_stop", "ts": time.time(),
                            "iso": datetime.now().isoformat()}) + "\n")


if __name__ == "__main__":
    main()
