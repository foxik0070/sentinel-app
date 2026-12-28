#!/usr/bin/env python3
"""Pictures of the application from the drawings of Sentinel (sentinel-visuals/out): launcher icon, splash screen, icon
of notifications, heads and the figure inside the app. Needs rsvg-convert and Pillow.

    tool/drawings.py /path/to/sentinel-visuals/out
"""
import io
import os
import re
import subprocess
import sys

from PIL import Image

OUT = sys.argv[1]
APP = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RES = APP + "/android/app/src/main/res"
DENSITY = {"mdpi": 1, "hdpi": 1.5, "xhdpi": 2, "xxhdpi": 3, "xxxhdpi": 4}


def drawing(name, size, box=None):
    """tool/<name>.svg in a square of `size` pixels; `box` = the part of the drawing to take."""
    svg = open(f"{APP}/tool/{name}.svg").read()
    if box:
        svg = svg.replace('viewBox="-54 -54 108 108"', f'viewBox="{box}"')
    png = subprocess.run(["rsvg-convert", "-w", str(size), "-h", str(size)], input=svg.encode(), capture_output=True, check=True).stdout
    return Image.open(io.BytesIO(png)).convert("RGBA")


def save(image, path):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    image.save(path, optimize=True) if path.endswith("png") else image.save(path, quality=88, method=6)


CLOSE = "-37 -37 74 74"   # the shield without the room a launcher needs
for name, k in DENSITY.items():
    save(drawing("icon", round(108 * k)), f"{RES}/drawable-{name}/ic_launcher_foreground.png")
    save(drawing("icon-shape", round(108 * k)), f"{RES}/drawable-{name}/ic_launcher_monochrome.png")
    save(drawing("icon-small", round(24 * k)), f"{RES}/drawable-{name}/ic_notice.png")
    save(drawing("icon-small", round(24 * k)), f"{RES}/drawable-{name}/ic_bg_service_small.png")   # of the background service
    save(drawing("icon", round(120 * k), CLOSE), f"{RES}/drawable-{name}/splash_head.png")
    save(drawing("icon", round(48 * k), CLOSE), f"{RES}/mipmap-{name}/launcher_icon.png")

save(drawing("icon", 288, CLOSE), APP + "/assets/drawn/app.webp")
other = open(OUT + "/commander/head.svg").read()
other = re.sub(r'<rect width="512".*?/><circle cx="256" cy="256" r="232".*?/>', "", other)
png = subprocess.run(["rsvg-convert", "-w", "192"], input=other.encode(), capture_output=True, check=True).stdout
i = Image.open(io.BytesIO(png)).convert("RGBA")
save(i.crop(i.getbbox()), APP + "/assets/drawn/commander.webp")
# the whole robot without the paper, the thin circles and the shadow; cutout.png there has the antenna cut off
full = open(OUT + "/app/full.svg").read()
full = re.sub(r'(<svg[^>]*>)<rect .*?/>(?:<circle .*?/>){3}<ellipse .*?/>', r"\1", full, count=1)
png = subprocess.run(["rsvg-convert", "-h", "1280"], input=full.encode(), capture_output=True, check=True).stdout
figure = Image.open(io.BytesIO(png)).convert("RGBA")
figure = figure.crop(figure.getbbox())
save(figure.resize((round(figure.width * 480 / figure.height), 480), Image.LANCZOS), APP + "/assets/drawn/figure.webp")
