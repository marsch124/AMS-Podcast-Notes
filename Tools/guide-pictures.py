#!/usr/bin/env python3
"""Cuts the pictures of How it works out of whole-screen pictures of the app with invented data.
Usage: guide-pictures.py <folder> [only these names]   with <name>-day.png and <name>-night.png in it: the iPhone's at 3 pixels a point,
the Mac's window at 2. Writes App/Resources/Guide.xcassets/guide-<name>.imageset (day, and night as the dark look)."""
import json, os, sys
from PIL import Image
src = sys.argv[1]; out = os.path.join(os.path.dirname(__file__), "..", "App/Resources/Guide.xcassets")
# name: (pixels a point, top, bottom) in points; the whole width is kept.
CUT = {"small": (3, 716, 874), "player": (3, 60, 874), "speed": (3, 480, 850), "episode": (3, 60, 874), "notes": (3, 100, 508), "note": (3, 56, 540), "words": (3, 300, 622), "shows": (3, 56, 610), "queue": (3, 118, 448), "search": (3, 118, 376), "mac": (2, 0, 0),
       "find": (3, 56, 640), "several": (3, 56, 740), "bin": (3, 56, 300), "send": (3, 400, 874), "sendself": (3, 62, 750), "shelf": (3, 56, 590), "newepisode": (3, 62, 590), "look": (3, 62, 790), "check": (3, 62, 560)}
ONLY = sys.argv[2:]
for name, (scale, top, bottom) in CUT.items():
    if ONLY and name not in ONLY: continue
    d = os.path.join(out, f"guide-{name}.imageset"); os.makedirs(d, exist_ok=True); images = []
    for look in ("day", "night"):
        im = Image.open(os.path.join(src, f"{name}-{look}.png")).convert("RGB")
        if bottom: im = im.crop((0, top * scale, im.width, min(im.height, bottom * scale)))
        im = im.resize((round(im.width / scale * 2), round(im.height / scale * 2)), Image.LANCZOS)
        im.quantize(256, dither=Image.Dither.NONE).save(os.path.join(d, f"{name}-{look}.png"), optimize=True)
        e = {"idiom": "universal", "scale": "2x", "filename": f"{name}-{look}.png"}
        if look == "night": e["appearances"] = [{"appearance": "luminosity", "value": "dark"}]
        images.append(e)
    json.dump({"images": images, "info": {"author": "xcode", "version": 1}}, open(os.path.join(d, "Contents.json"), "w"), indent=1)
    print(name, im.width / 2, im.height / 2)
