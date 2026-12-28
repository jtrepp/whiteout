#!/usr/bin/env python3
"""Generate the synthetic Stevens Pass ski-day GPX fixture used by the replay tests.

The track is built only from the bundled OpenSkiData lift and run geometry
(App/Resources/stevens_pass.geojson). It is not a recording of any real ski day:
timestamps start at a fixed, arbitrary 2026-01-15 09:00 Pacific and points are
resampled along the published lift and trail lines.

Usage: python3 scripts/make_synthetic_fixture.py
"""
import json
import math
from datetime import datetime, timedelta, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
MAP = ROOT / "App" / "Resources" / "stevens_pass.geojson"
OUT = ROOT / "Tests" / "SkiTrackerKitTests" / "Fixtures" / "synthetic_stevens_pass_day.gpx"

START = datetime(2026, 1, 15, 17, 0, 0, tzinfo=timezone.utc)  # 09:00 PST, arbitrary
STEP = 2.0  # seconds between fixes
LIFT_SPEED = 2.6  # m/s
RUN_SPEED = 9.0  # m/s
SPIKE_SPEED = 45.0  # m/s, one isolated GPS speed spike that the cleaner must reject

# (kind, feature name, pause seconds after the segment)
PLAN = [
    ("idle", None, 40),
    ("lift", "Brooks Express", 12),
    ("run", "Broadway", 40),
    ("lift", "Brooks Express", 12),
    ("run", "Brennan's Trail", 45),
    ("lift", "Hogsback Express", 12),
    ("run", "Blue Trail", 45),
    ("lift", "Hogsback Express", 12),
    ("run", "Haagen Hill", 40),
    ("lift", "Tye Mill", 12),
    ("run", "Gun Tower", 60),
]


def dist(a, b):
    return math.hypot((a[0] - b[0]) * 111_320 * math.cos(math.radians(47.74)), (a[1] - b[1]) * 110_540)


def load_line(features, kind, name, near):
    best = None
    for f in features:
        p = f["properties"]
        if p["kind"] != kind or p["name"] != name:
            continue
        c = f["geometry"]["coordinates"]
        gap = dist(c[0], near) if near else 0
        if best is None or gap < best[0]:
            best = (gap, c)
    if best is None:
        raise SystemExit(f"missing {kind} {name}")
    return best[1]


def resample(line, speed):
    """Yield points every STEP seconds moving at `speed` along the line."""
    seg = [dist(line[i], line[i + 1]) for i in range(len(line) - 1)]
    total = sum(seg)
    duration = total / speed
    n = max(1, int(duration / STEP))
    pts = []
    for k in range(n + 1):
        target = min(total, k * STEP * speed)
        acc = 0.0
        for i, s in enumerate(seg):
            if acc + s >= target or i == len(seg) - 1:
                f = 0 if s == 0 else min(1.0, (target - acc) / s)
                a, b = line[i], line[i + 1]
                pts.append([a[j] + (b[j] - a[j]) * f for j in range(3)])
                break
            acc += s
    return pts


def main():
    features = json.loads(MAP.read_text())["features"]
    samples = []  # (lon, lat, ele, speed)
    cursor = None
    for kind, name, pause in PLAN:
        if kind == "idle":
            base = load_line(features, "lift", "Brooks Express", None)[0]
            cursor = base
            for _ in range(int(pause / STEP)):
                samples.append((base[0], base[1], base[2], 0.1))
            continue
        line = load_line(features, kind, name, cursor)
        speed = LIFT_SPEED if kind == "lift" else RUN_SPEED
        pts = resample(line, speed)
        for p in pts:
            samples.append((p[0], p[1], p[2], speed))
        cursor = line[-1]
        for _ in range(int(pause / STEP)):
            samples.append((cursor[0], cursor[1], cursor[2], 0.1))

    # One isolated speed spike in the middle of the day.
    spike_at = len(samples) // 2
    while samples[spike_at][3] < 5:
        spike_at += 1
    lon, lat, ele, _ = samples[spike_at]
    samples[spike_at] = (lon, lat, ele, SPIKE_SPEED)

    lines = [
        '<?xml version="1.0" encoding="UTF-8"?>',
        '<gpx version="1.1" creator="Whiteout synthetic fixture" xmlns="http://www.topografix.com/GPX/1/1"'
        ' xmlns:gpxtpx="http://www.garmin.com/xmlschemas/TrackPointExtension/v1">',
        "  <metadata>",
        "    <name>Synthetic Stevens Pass ski day</name>",
        "    <desc>Generated from bundled OpenSkiData lift and run geometry. Not a real recording.</desc>",
        "  </metadata>",
        "  <trk>",
        "    <name>Synthetic Stevens Pass ski day</name>",
        "    <trkseg>",
    ]
    t = START
    for lon, lat, ele, speed in samples:
        ts = t.strftime("%Y-%m-%dT%H:%M:%SZ")
        lines.append(
            f'      <trkpt lat="{lat:.6f}" lon="{lon:.6f}"><ele>{ele:.1f}</ele><time>{ts}</time>'
            f"<extensions><gpxtpx:TrackPointExtension><gpxtpx:speed>{speed:.2f}</gpxtpx:speed>"
            "</gpxtpx:TrackPointExtension></extensions></trkpt>"
        )
        t += timedelta(seconds=STEP)
    lines += ["    </trkseg>", "  </trk>", "</gpx>", ""]
    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text("\n".join(lines))
    print(f"wrote {OUT.relative_to(ROOT)} with {len(samples)} points")


if __name__ == "__main__":
    main()
