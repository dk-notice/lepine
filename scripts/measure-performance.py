#!/usr/bin/env python3
# Steps the running window through each mode, frame rate and sample count over the control
# channel and prints one row per run: frames' pass times beside the GPU's watts, clock and idle
# time from powermetrics (step 11b-2; results in docs/features/performance.md).
#
#   scripts/measure-performance.py [--seconds 15] [--powermetrics build/powermetrics.txt]
#                                  [--only <label>] [--soak <seconds>]
#   scripts/measure-performance.py --settling build/settle [--limit 2.5] [--only <label>]
#
# Settling times need `swift` (Xcode). Before it: open the app with the control channel, full screen if that is what is measured
# (open build/Lepine.app --args --control; the script sets fullscreen on), keep the display awake
# (caffeinate -d), and in another terminal start
#   sudo powermetrics -i 1000 --samplers gpu_power,cpu_power,thermal -o build/powermetrics.txt
# which samples once a second until stopped with Ctrl-C. Without --powermetrics the power
# columns are left out. The script changes the app's View settings (the owner's own, kept for
# the next launch): note them first (defaults export io.github.dk-notice.lepine <file>) and
# import them afterwards.
#
# Each run sets every option to a known value (the defaults, but one path a pixel, then the run's
# own), waits 5 s for the clock and the picture to settle in (15 s for Performance → Ray Tracing Paths →
# Fill the GPU, step 12b, which adds about a path a second), then asks `frames <seconds>`. Each row
# gives the paths a pixel traced at the start and end of its check. At the end the script sets
# `samples auto`, so Performance → Ray Tracing Paths chooses the paths again. The powermetrics samples
# whose interval lies wholly inside that window are averaged for the run. A run whose `frames`
# shows a frame not shown (a failed or hung GPU frame, docs/bugs.md) is marked "!" and should be
# taken again with --only.
#
# --soak <seconds> runs only the heaviest mode (ray tracing, accumulation, 4 samples, 120 fps)
# for that long, as 60-second `frames` checks back to back, to see whether heat changes anything.
#
# --settling <folder> measures, for the same runs, how many frames the grain takes to settle
# after a camera move (a 0.3 rad turn and back) against a 256-sample still, with the watch
# stopped, through scripts/settling-time.swift; each run's 120 frames and still stay in the
# folder. Seconds are frames ÷ the chosen frame rate, so they are wrong for a mode that can't keep
# it (MetalFX full screen). It sets the speed back to real time at the end and leaves the camera
# at View → Reset View's.
import argparse
import datetime
import os
import re
import socket
import subprocess
import sys
import time

SOCKET = os.path.join(subprocess.run(["getconf", "DARWIN_USER_TEMP_DIR"], capture_output=True,
                                     text=True).stdout.strip(), "lepine-control.sock")

# Every option a run might change, at the app's defaults (ViewSettings), statistics off so its
# overlay costs nothing; except one path a pixel, as before step 12b, so the modes compare with
# step 11b-2's table. The "fill" runs fill the GPU, the app's default since step 12b.
BASE = [("dial", "ring"), ("frame", "on"), ("finishes", "all"), ("antialiasing", "on"),
        ("depth-of-field", "off"), ("statistics", "off"), ("speed", "real-time"), ("samples", "auto"),
        ("paths", "one"),
        ("ray-tracing", "on"), ("denoiser", "accumulation"), ("ambient-occlusion", "on"),
        ("reflections", "on"), ("lamp-shadows", "on")]

MODES = {
    "ray-traced, accumulation": [("ray-tracing", "on"), ("denoiser", "accumulation")],
    "ray-traced, MetalFX": [("ray-tracing", "on"), ("denoiser", "metalFX")],
    "ambient occlusion": [("ray-tracing", "off"), ("ambient-occlusion", "on")],
    "plain studio light": [("ray-tracing", "off"), ("ambient-occlusion", "off")],
}


def runs():
    """(label, settings): every mode at every frame rate, then 2 and 4 samples a pixel."""
    for rate in ("120", "60", "30"):
        for mode, settings in MODES.items():
            yield f"{mode} @{rate}", settings + [("frame-rate", rate)]
    for rate in ("120", "60", "30"):
        yield (f"ray-traced, accumulation, fill @{rate}",
               MODES["ray-traced, accumulation"] + [("paths", "fill"), ("frame-rate", rate)])
    for samples in ("2", "4"):
        for rate in ("120", "60", "30"):
            yield (f"ray-traced, accumulation, {samples} samples @{rate}",
                   MODES["ray-traced, accumulation"] + [("samples", samples), ("frame-rate", rate)])


def send(*lines, timeout=80):
    """Sends lines on one connection and returns the replies, one per line."""
    with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as s:
        s.settimeout(timeout)
        try:
            s.connect(SOCKET)
        except (ConnectionRefusedError, FileNotFoundError):
            sys.exit(f"no control channel at {SOCKET}: open build/Lepine.app --args --control")
        s.sendall(("".join(line + "\n" for line in lines)).encode())
        data = b""
        while data.count(b"\n") < len(lines):
            chunk = s.recv(65536)
            if not chunk:
                break
            data += chunk
    replies = data.decode().splitlines()
    for line, reply in zip(lines, replies):
        if reply.startswith("error"):
            sys.exit(f"{line!r}: {reply}")
    return replies


def frames_fields(reply):
    """`frames` reply → {name: value}, with passes kept apart."""
    words = reply.split()
    head, passes = words, []
    if "passes" in words:
        i = words.index("passes")
        head, passes = words[:i], words[i + 1:]
    fields = {head[i]: head[i + 1] for i in range(0, len(head) - 1, 2)}
    fields["passes"] = dict(zip(passes[0::2], passes[1::2]))
    return fields


SAMPLE = re.compile(r"\*\*\* Sampled system activity \((.+?)\) \(([\d.]+)ms elapsed\)")


def power_samples(path):
    """powermetrics' text output → [(end time, {name: number or text})]."""
    samples = []
    with open(path, errors="replace") as f:
        text = f.read()
    for block in text.split("*** Sampled system activity")[1:]:
        m = SAMPLE.match("*** Sampled system activity" + block)
        if not m:
            continue
        stamp = re.sub(r"\s+", " ", m.group(1))
        try:
            end = datetime.datetime.strptime(stamp, "%a %b %d %H:%M:%S %Y %z").timestamp()
        except ValueError:
            continue
        values = {"elapsed": float(m.group(2))}
        for name, pattern in [("gpu-mw", r"GPU Power: (\d+) mW"),
                              ("cpu-mw", r"CPU Power: (\d+) mW"),
                              ("gpu-mhz", r"GPU HW active frequency: (\d+) MHz"),
                              ("gpu-active", r"GPU HW active residency:\s+([\d.]+)%"),
                              ("gpu-idle", r"GPU idle residency:\s+([\d.]+)%")]:
            v = re.search(pattern, block)
            if v:
                values[name] = float(v.group(1))
        p = re.search(r"Current pressure level: (\w+)", block)
        if p:
            values["pressure"] = p.group(1)
        samples.append((end, values))
    return samples


def power_over(path, start, end):
    """Means of the samples that lie wholly inside [start, end], and the pressures seen.
    powermetrics stamps a sample's end to the whole second, so its real end may be up to 1 s
    after the stamp."""
    inside = [v for t, v in power_samples(path)
              if t - v["elapsed"] / 1000 >= start and t + 1 <= end]
    if not inside:
        return None
    mean = {}
    for name in ("gpu-mw", "cpu-mw", "gpu-mhz", "gpu-active", "gpu-idle"):
        values = [v[name] for v in inside if name in v]
        if values:
            mean[name] = sum(values) / len(values)
    mean["pressure"] = "/".join(sorted({v.get("pressure", "?") for v in inside}))
    mean["count"] = len(inside)
    return mean


def warm_up(settings):
    """Seconds to wait after setting a run's options: longer while the path budget climbs."""
    return 15 if ("paths", "fill") in settings else 5


def measure(label, settings, seconds, powermetrics):
    send(*[f"set {k} {v}" for k, v in BASE + settings])
    time.sleep(warm_up(settings))
    first = send("get samples")[0]
    start = time.time()
    reply = send(f"frames {seconds}")[0]
    end = time.time()
    last = send("get samples")[0]
    f = frames_fields(reply)
    row = {"label": label, "start": start, "end": end, "reply": reply, "frames": f,
           "paths": first if first == last else f"{first}→{last}"}
    if powermetrics:
        time.sleep(1.5)  # the sample covering the window's last second is written after it
        row["power"] = power_over(powermetrics, start, end)
    return row


def print_row(row):
    f, p = row["frames"], row.get("power")
    # A frame not shown or failed on the GPU (a hang), or a path dropped: take the measurement again.
    bad = "!" if any(f.get(k, "0") != "0" for k in ("not-shown", "failed", "bad-paths")) else " "
    passes = " ".join(f"{k} {v}" for k, v in f["passes"].items())
    line = (f"{bad} {row['label']:<44} paths {row['paths']:>4} fps {int(f['frames']) / float(f['over']):6.1f} "
            f"missed {f['missed']:>4} not-shown {f.get('not-shown', '0'):>4} gpu-ms {f.get('gpu-ms', '-'):>6} slowest {f.get('slowest-ms', '-'):>6}")
    if p:
        line += (f" | gpu {p.get('gpu-mw', 0) / 1000:5.1f} W cpu {p.get('cpu-mw', 0) / 1000:5.1f} W "
                 f"clock {p.get('gpu-mhz', 0):5.0f} MHz idle {p.get('gpu-idle', 0):5.1f}% "
                 f"pressure {p['pressure']} ({p['count']} s)")
    elif row.get("power", 0) is None:
        line += " | no powermetrics samples inside the run"
    print(line, flush=True)
    print(f"    {time.strftime('%H:%M:%S', time.localtime(row['start']))}–"
          f"{time.strftime('%H:%M:%S', time.localtime(row['end']))} thermal {f.get('thermal')} "
          f"passes {passes}", flush=True)


def settle(label, settings, folder, limit):
    """Frames and seconds the grain takes to settle after a camera move, against a 256-sample
    still of the same view, with the watch stopped (control-channel.md, "Settling time")."""
    rate = dict(settings)["frame-rate"]
    # The watch stands still on purpose while this runs: to the eye the window looks hung.
    send(*[f"set {k} {v}" for k, v in BASE + settings + [("speed", "stopped")]], "reset-view")
    time.sleep(warm_up(settings))  # the clock stops on the app's next update; the budget climbs
    yaw = float(send("camera")[0].split()[1])
    run = os.path.join(folder, re.sub(r"[^a-z0-9]+", "-", label.lower()).strip("-"))
    subprocess.run(["rm", "-rf", run])
    os.makedirs(run)
    first = send("get samples")[0]
    send(f"still 256 {run}/still.png", f"camera yaw {yaw + 0.3}", timeout=120)
    time.sleep(1)  # frames drawn turned away, to settle from
    send(f"camera yaw {yaw}", f"record 120 {run}/frames", timeout=120)
    # Recording copies each frame off the GPU, which can cost the path budget a path.
    recorded = send("get samples")[0]
    paths = first if first == recorded else f"{first}→{recorded}"
    script = os.path.join(os.path.dirname(os.path.abspath(__file__)), "settling-time.swift")
    result = subprocess.run(["swift", "-O", script, f"{run}/frames",
                             f"{run}/still.png", str(limit)], capture_output=True, text=True)
    last = result.stdout.strip().splitlines()[-1] if result.stdout.strip() else result.stderr.strip()
    m = re.search(r"^settled at frame (\d+)", last)
    after = f" = {int(m.group(1)) / float(rate):.2f} s" if m else ""
    print(f"  {label:<44} paths {paths:>5} {last}{after}", flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--seconds", type=int, default=15, choices=range(1, 61), metavar="1-60",
                        help="each run's `frames` check (the app takes 1 to 60 s)")
    parser.add_argument("--powermetrics")
    parser.add_argument("--only", help="run only the labels containing this text")
    kind = parser.add_mutually_exclusive_group()
    kind.add_argument("--soak", type=int, help="run the heaviest mode this many seconds")
    kind.add_argument("--settling", metavar="FOLDER",
                      help="measure settling times instead, keeping the frames in FOLDER")
    parser.add_argument("--limit", type=float, default=2.5, help="settled within this many levels")
    args = parser.parse_args()
    if args.soak and args.only:
        parser.error("--soak runs one mode only; --only doesn't apply")
    if not os.path.exists(SOCKET):
        sys.exit(f"no control channel at {SOCKET}: open build/Lepine.app --args --control")
    # The view decides how many pixels are ray-traced, so every session measures the same one.
    # A drag on the window during a session turns the camera and spoils the runs after it.
    send("set fullscreen on", "reset-view")
    time.sleep(3)  # the full-screen animation
    try:
        run_all(args)
    finally:
        # A run's fixed `samples` would otherwise override Performance → Ray Tracing Paths until relaunch.
        send("set samples auto")


def run_all(args):
    if args.soak:
        # Each minute sets the same options again (samples goes to auto and back to 4 for a moment), then
        # waits the usual 5 s before its check.
        settings = MODES["ray-traced, accumulation"] + [("samples", "4"), ("frame-rate", "120")]
        for n in range(max(1, args.soak // 60)):
            print_row(measure(f"soak, 4 samples @120, minute {n + 1}", settings, 60, args.powermetrics))
        return
    for label, settings in runs():
        if args.only and args.only not in label:
            continue
        if args.settling:
            settle(label, settings, os.path.abspath(args.settling), args.limit)
        else:
            print_row(measure(label, settings, args.seconds, args.powermetrics))
    if args.settling:
        send("set speed real-time")


if __name__ == "__main__":
    main()
