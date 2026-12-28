#!/usr/bin/env python3
"""Clip OpenSkiData runs.geojson and lifts.geojson to Stevens Pass, WA.

Respects OpenSkiData's 1 pull/day rule by caching raw exports in /tmp/openskidata.
Produces a compact GeoJSON FeatureCollection at App/Resources/stevens_pass.geojson
and a copy for SwiftPM tests at Sources/SkiTrackerKit/Resources/stevens_pass.geojson.
"""

from __future__ import annotations

import argparse
import json
import os
import urllib.request
from pathlib import Path
from typing import Any

RUNS_URL = "https://tiles.openskimap.org/geojson/runs.geojson"
LIFTS_URL = "https://tiles.openskimap.org/geojson/lifts.geojson"

# Stevens Pass Resort bounding box (lat/lon)
MIN_LAT, MAX_LAT = 47.710, 47.780
MIN_LON, MAX_LON = -121.145, -121.050


def ensure_cached(url: str, dest: Path) -> Path:
    dest.parent.mkdir(parents=True, exist_ok=True)
    if dest.exists() and dest.stat().st_size > 0:
        return dest
    req = urllib.request.Request(url, headers={"User-Agent": "Whiteout/1.0"})
    with urllib.request.urlopen(req, timeout=180) as resp, open(dest, "wb") as out:
        while True:
            chunk = resp.read(1024 * 1024)
            if not chunk:
                break
            out.write(chunk)
    return dest


def iter_coords(geom: dict[str, Any]):
    gtype = geom.get("type")
    coords = geom.get("coordinates") or []
    if gtype == "Point":
        yield coords
    elif gtype in ("LineString", "MultiPoint"):
        for c in coords:
            yield c
    elif gtype in ("MultiLineString", "Polygon"):
        for ring in coords:
            for c in ring:
                yield c
    elif gtype == "MultiPolygon":
        for poly in coords:
            for ring in poly:
                for c in ring:
                    yield c


def in_stevens_bbox(geom: dict[str, Any]) -> bool:
    for c in iter_coords(geom):
        if len(c) >= 2:
            lon, lat = c[0], c[1]
            if MIN_LON <= lon <= MAX_LON and MIN_LAT <= lat <= MAX_LAT:
                return True
    return False


def matches_stevens_area(props: dict[str, Any]) -> bool:
    for area in props.get("skiAreas") or []:
        name = (area.get("properties") or {}).get("name") or ""
        if "stevens pass" in name.lower():
            return True
    return False


def round_coords(coords: Any) -> Any:
    if isinstance(coords, (int, float)):
        return round(float(coords), 5)
    if isinstance(coords, list):
        if coords and isinstance(coords[0], (int, float)):
            # [lon, lat] or [lon, lat, ele]
            out = [round(float(coords[0]), 5), round(float(coords[1]), 5)]
            if len(coords) >= 3 and coords[2] is not None:
                out.append(round(float(coords[2]), 1))
            return out
        return [round_coords(c) for c in coords]
    return coords


def normalize_lines(geom: dict[str, Any]) -> list[list[list[float]]]:
    gtype = geom.get("type")
    coords = geom.get("coordinates") or []
    if gtype == "LineString":
        return [round_coords(coords)]
    if gtype == "MultiLineString":
        return [round_coords(line) for line in coords]
    if gtype == "Polygon" and coords:
        return [round_coords(coords[0])]
    return []


def clip_collection(path: Path, kind: str) -> list[dict[str, Any]]:
    with open(path, "r", encoding="utf-8") as f:
        data = json.load(f)
    kept: list[dict[str, Any]] = []
    for feat in data.get("features") or []:
        geom = feat.get("geometry") or {}
        props = feat.get("properties") or {}
        if not (matches_stevens_area(props) or in_stevens_bbox(geom)):
            continue
        if kind == "run":
            uses = props.get("uses") or []
            if uses and "downhill" not in uses and "freeride" not in uses:
                continue
        lines = normalize_lines(geom)
        if not lines:
            continue
        clean_geom = (
            {"type": "LineString", "coordinates": lines[0]}
            if len(lines) == 1
            else {"type": "MultiLineString", "coordinates": lines}
        )
        name = props.get("name") or props.get("ref") or ("Unnamed Run" if kind == "run" else "Unnamed Lift")
        clean_props: dict[str, Any] = {
            "id": str(props.get("id") or f"{kind}-{len(kept)}"),
            "kind": kind,
            "name": name,
            "difficulty": props.get("difficulty") or ("lift" if kind == "lift" else "unknown"),
        }
        if kind == "lift":
            if props.get("liftType"):
                clean_props["liftType"] = props["liftType"]
            if props.get("capacity"):
                clean_props["capacity"] = props["capacity"]
        else:
            if props.get("grooming"):
                clean_props["grooming"] = props["grooming"]
            if props.get("gladed") is not None:
                clean_props["gladed"] = bool(props["gladed"])
        kept.append({"type": "Feature", "properties": clean_props, "geometry": clean_geom})
    return kept


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--cache-dir", default="/tmp/openskidata")
    parser.add_argument("--out", default="App/Resources/stevens_pass.geojson")
    parser.add_argument("--kit-out", default="Sources/SkiTrackerKit/Resources/stevens_pass.geojson")
    args = parser.parse_args()

    cache = Path(args.cache_dir)
    runs_path = ensure_cached(RUNS_URL, cache / "runs.geojson")
    lifts_path = ensure_cached(LIFTS_URL, cache / "lifts.geojson")

    runs = clip_collection(runs_path, "run")
    lifts = clip_collection(lifts_path, "lift")

    fc = {
        "type": "FeatureCollection",
        "metadata": {
            "resort": "Stevens Pass",
            "source": "OpenSkiData.org (OSM + Skimap.org)",
            "runCount": len(runs),
            "liftCount": len(lifts),
            "bbox": [MIN_LON, MIN_LAT, MAX_LON, MAX_LAT],
        },
        "features": lifts + runs,
    }

    payload = json.dumps(fc, separators=(",", ":"))
    for target in (Path(args.out), Path(args.kit_out)):
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_text(payload, encoding="utf-8")

    print(f"Wrote {len(runs)} runs and {len(lifts)} lifts ({len(payload):,} bytes)")
    print("Lifts:", sorted({f['properties']['name'] for f in lifts}))
    print("Sample runs:", sorted({f['properties']['name'] for f in runs})[:20])


if __name__ == "__main__":
    main()
