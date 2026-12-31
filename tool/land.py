#!/usr/bin/env python3
"""The land of the globe of the watch: dots on a grid that are inside a country.

    tool/land.py countries.geojson wear/src/main/res/raw/land.bin

The input is the Natural Earth map of countries (public domain), for example the one of Sentinel Alert. The output is
pairs of latitude and longitude in hundredths of a degree, two big-endian 16-bit numbers each.
"""
import json
import math
import struct
import sys

STEP = 3.5  # degrees


def rings(geometry):
    polygons = geometry["coordinates"] if geometry["type"] == "MultiPolygon" else [geometry["coordinates"]]
    for polygon in polygons:
        yield polygon[0]  # holes are lakes and enclaves, too small for these dots


def inside(x, y, ring):
    hit = False
    for (x1, y1), (x2, y2) in zip(ring, ring[1:] + ring[:1]):
        if (y1 > y) != (y2 > y) and x < (x2 - x1) * (y - y1) / (y2 - y1) + x1:
            hit = not hit
    return hit


def main(source, target):
    with open(source, encoding="utf-8") as f:
        land = [r for feature in json.load(f)["features"] for r in rings(feature["geometry"])]
    boxes = [(min(p[0] for p in r), max(p[0] for p in r), min(p[1] for p in r), max(p[1] for p in r), r) for r in land]
    out = bytearray()
    lat = -56.0  # without Antarctica
    while lat <= 82:
        n = max(1, round(360 * math.cos(math.radians(lat)) / STEP))
        for i in range(n):
            lon = -180 + 360 * i / n
            if any(a <= lon <= b and c <= lat <= d and inside(lon, lat, r) for a, b, c, d, r in boxes):
                out += struct.pack(">hh", round(lat * 100), round(lon * 100))
        lat += STEP
    with open(target, "wb") as f:
        f.write(out)
    print(len(out) // 4, "dots")


if __name__ == "__main__":
    main(*sys.argv[1:3])
