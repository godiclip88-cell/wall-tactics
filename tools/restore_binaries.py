#!/usr/bin/env python3
"""Restore WALL TACTICS binary assets (fonts + images) — idempotent.

Fonts:
  * Vazir-Regular.ttf / Vazir-Bold.ttf  -> extracted from the official
    Vazirmatn v33.003 release (the local files are byte-identical to it,
    SHA-256 verified: b69fd4c680b8f3f2 / f635fdbea28f265d).
  * UIFont.ttf / UIFontBold.ttf         -> DejaVu Sans / DejaVu Sans Bold 2.37
    (local files are byte-identical, SHA-256 verified:
    57f73e11f5199943... / a4c5bc453ca281d9...). Copied from the system font
    directory when present, otherwise downloaded from the DejaVu release.

Images:
  * splash.png, icon_192.png, icon_adaptive_fg.png, icon_adaptive_bg.png
    -> generated with Pillow by tools/generate_images.py (game visual identity).

Any target that already exists (non-empty) is left untouched, so re-running
never clobbers committed binaries. Prints a JSON summary of what it did.
"""
import hashlib
import io
import json
import os
import shutil
import sys
import urllib.request
import zipfile

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)

VAZIRMATN_URL = "https://github.com/rastikerdar/vazirmatn/releases/download/v33.003/vazirmatn-v33.003.zip"
VAZIRMATN_MEMBERS = {
    "fonts/ttf/Vazirmatn-Regular.ttf": "assets/fonts/Vazir-Regular.ttf",
    "fonts/ttf/Vazirmatn-Bold.ttf": "assets/fonts/Vazir-Bold.ttf",
}
VAZIR_EXPECTED = {
    "assets/fonts/Vazir-Regular.ttf": "b69fd4c680b8f3f2",
    "assets/fonts/Vazir-Bold.ttf": "f635fdbea28f265d",
}
DEJAVU_URL = "https://github.com/dejavu-fonts/dejavu-fonts/releases/download/version_2_37/dejavu-fonts-ttf-2.37.zip"
DEJAVU_SYSTEM = [
    "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",
    "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf",
]
DEJAVU_MEMBERS = {
    "dejavu-fonts-ttf-2.37/ttf/DejaVuSans.ttf": "assets/fonts/UIFont.ttf",
    "dejavu-fonts-ttf-2.37/ttf/DejaVuSans-Bold.ttf": "assets/fonts/UIFontBold.ttf",
}
DEJAVU_EXPECTED = {
    "assets/fonts/UIFont.ttf": "57f73e11f5199943",
    "assets/fonts/UIFontBold.ttf": "a4c5bc453ca281d9",
}

report = {"restored": [], "skipped": [], "warnings": []}


def sha16(path):
    with open(path, "rb") as f:
        return hashlib.sha256(f.read()).hexdigest()[:16]


def needs(target):
    if os.path.exists(target) and os.path.getsize(target) > 0:
        report["skipped"].append(target)
        return False
    return True


def install(src_bytes, target):
    os.makedirs(os.path.dirname(target), exist_ok=True)
    with open(target, "wb") as f:
        f.write(src_bytes)
    exp = VAZIR_EXPECTED.get(target) or DEJAVU_EXPECTED.get(target)
    got = sha16(target)
    if exp and got != exp:
        report["warnings"].append(f"{target}: sha {got} != expected {exp} (installing anyway)")
    report["restored"].append(target)


def restore_vazir():
    targets = ["assets/fonts/Vazir-Regular.ttf", "assets/fonts/Vazir-Bold.ttf"]
    if not any(needs(t) for t in targets):
        return
    data = urllib.request.urlopen(VAZIRMATN_URL, timeout=180).read()
    with zipfile.ZipFile(io.BytesIO(data)) as z:
        for member, target in VAZIRMATN_MEMBERS.items():
            if needs(target):
                install(z.read(member), target)


def restore_dejavu():
    targets = ["assets/fonts/UIFont.ttf", "assets/fonts/UIFontBold.ttf"]
    if not any(needs(t) for t in targets):
        return
    if os.path.exists(DEJAVU_SYSTEM[0]) and os.path.exists(DEJAVU_SYSTEM[1]):
        for src, target in zip(DEJAVU_SYSTEM, targets):
            if needs(target):
                install(open(src, "rb").read(), target)
        return
    data = urllib.request.urlopen(DEJAVU_URL, timeout=300).read()
    with zipfile.ZipFile(io.BytesIO(data)) as z:
        for member, target in DEJAVU_MEMBERS.items():
            if needs(target):
                install(z.read(member), target)


def restore_images():
    missing = [n for n in ("splash.png", "icon_192.png", "icon_adaptive_fg.png", "icon_adaptive_bg.png")
               if needs(os.path.join("assets/images", n))]
    if not missing:
        return
    sys.path.insert(0, HERE)
    import generate_images
    font_bold = os.path.join(ROOT, "assets/fonts/UIFontBold.ttf")
    if not os.path.exists(font_bold):
        font_bold = None
    generate_images.main(os.path.join(ROOT, "assets/images"), font_bold)
    for n in missing:
        report["restored"].append(os.path.join("assets/images", n))


def main():
    restore_vazir()
    restore_dejavu()
    restore_images()
    print(json.dumps(report, indent=2))


if __name__ == "__main__":
    main()
