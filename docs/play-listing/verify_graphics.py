#!/usr/bin/env python3
"""Check Play listing graphics against the sizes this folder is supposed to hold.

Run from the repo root:

    python3 docs/play-listing/verify_graphics.py
"""
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent / "graphics"

EXPECT = {
    "icon.png": ((512, 512), {"RGBA"}, 1024 * 1024),
    "feature-graphic.png": ((1024, 500), {"RGB"}, None),
}


def check(path: Path, size, modes, max_bytes=None):
    im = Image.open(path)
    problems = []
    if im.size != size:
        problems.append(f"size {im.size} != {size}")
    if im.mode not in modes:
        problems.append(f"mode {im.mode} not in {modes}")
    if im.format != "PNG":
        problems.append(f"format {im.format}")
    if max_bytes is not None and path.stat().st_size >= max_bytes:
        problems.append(f"{path.stat().st_size} bytes >= {max_bytes}")
    w, h = im.size
    if min(w, h) < 320 or max(w, h) > 3840:
        problems.append("side outside 320–3840")
    return problems


def main():
    errors = []
    rows = []
    for name, (size, modes, max_bytes) in EXPECT.items():
        path = ROOT / name
        problems = check(path, size, modes, max_bytes) if path.is_file() else ["missing"]
        rows.append((str(path.relative_to(ROOT.parent)), path.stat().st_size if path.is_file() else 0, size if path.is_file() else None))
        if problems:
            errors.append(f"{name}: {', '.join(problems)}")

    groups = {
        "phone": (1080, 1920),
        "captioned": (1080, 1920),
        "tablet7": (1200, 1920),
        "tablet10": (1600, 2560),
    }
    counts = {key: 0 for key in groups}
    for key, size in groups.items():
        folder = ROOT / key
        files = sorted(folder.glob("*.png")) if folder.is_dir() else []
        counts[key] = len(files)
        for path in files:
            problems = check(path, size, {"RGB", "RGBA"})
            rows.append((str(path.relative_to(ROOT.parent)), path.stat().st_size, Image.open(path).size))
            if problems:
                errors.append(f"{key}/{path.name}: {', '.join(problems)}")
    if counts["phone"] < 6:
        errors.append(f"phone screenshots {counts['phone']} < 6")
    if counts["tablet7"] < 2 or counts["tablet10"] < 2:
        errors.append(f"tablet counts {counts}")

    print(f"{'file':<42} {'bytes':>10} {'px':>14}")
    for rel, nbytes, size in rows:
        print(f"{rel:<42} {nbytes:10} {str(size):>14}")
    if errors:
        print("FAILED")
        for err in errors:
            print(" -", err)
        raise SystemExit(1)
    print("OK")


if __name__ == "__main__":
    main()
