#!/usr/bin/env python3
"""Generate the weight-1 -> weight-2 landmark map for one clothing variant.

    python tools/make_variant_maps.py hips skirt
    python tools/make_variant_maps.py leg_right pants --method flow

Reads the variant's w1/w2 art from art/manifest.json (full 2600x3600 PNGs), takes its rectangle
from art/layout.json (run tools/prepare_pieces.py first) and writes
art/morph_maps/<slot>_<variant>.png, the name ClothingManager looks for by convention.
"""

import argparse
import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import generate_art_landmarks as landmarks  # noqa: E402

ART = landmarks.ART


def res_path(path: str) -> Path:
    return ART.parent / path.removeprefix("res://")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("slot")
    parser.add_argument("variant")
    parser.add_argument("--method", choices=["auto", "flow", "silhouette"], default="auto",
                        help="auto: silhouettes for legs, optical flow for everything else")
    parser.add_argument("--out-name", help="output file name without extension (default <slot>_<variant>)")
    args = parser.parse_args()

    manifest = json.loads((ART / "manifest.json").read_text(encoding="utf-8"))
    layout = json.loads((ART / "layout.json").read_text(encoding="utf-8"))
    try:
        stages = manifest["slots"][args.slot]["variants"][args.variant]["stages"]
    except KeyError:
        sys.exit(f"{args.slot}/{args.variant} is not in art/manifest.json")
    if "w1" not in stages or "w2" not in stages:
        sys.exit("The variant needs both w1 and w2 stages in the manifest.")
    rects = [e for e in layout["available"] if e["slot"] == args.slot and e["variant"] == args.variant]
    if not rects:
        sys.exit("Not in art/layout.json yet: run tools/prepare_pieces.py first.")
    rect = rects[0]

    first = landmarks.read_image(res_path(stages["w1"]))
    second = landmarks.read_image(res_path(stages["w2"]))
    method = args.method
    if method == "auto":
        method = "silhouette" if args.slot.startswith("leg_") else "flow"
    mapping = landmarks.leg_map(first, second, rect) if method == "silhouette" \
        else landmarks.clothing_map(first, second, rect)
    name = args.out_name or f"{args.slot}_{args.variant}"
    landmarks.OUTPUT.mkdir(exist_ok=True)
    landmarks.write_map(name, mapping)
    print(f"Wrote art/morph_maps/{name}.png ({method}, {rect['w']}x{rect['h']})")


if __name__ == "__main__":
    main()
