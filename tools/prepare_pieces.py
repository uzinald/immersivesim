#!/usr/bin/env python3
"""Trims every variant listed in art/manifest.json and writes art/layout.json.

Source art lives in art/parts/<slot>/<slot>_<variant>_w<stage>.png (full 2600x3600 canvas).
Trimmed pieces go to art/pieces/<slot>_<variant>.png (stage w1). layout.json lists the pieces of
the active outfit in drawing order (back to front) plus every other variant under "available".
Run:  python3 tools/prepare_pieces.py [outfit_name]
"""
import json
import sys
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
ART_DIR = ROOT / "art"
PIECES_DIR = ART_DIR / "pieces"
MANIFEST_PATH = ART_DIR / "manifest.json"
LAYOUT_PATH = ART_DIR / "layout.json"


def res_to_path(res_path: str) -> Path:
    return ROOT / res_path.removeprefix("res://")


def trim(slot: str, variant: str, source: str, padding: int, canvas: dict) -> dict:
    image = Image.open(res_to_path(source)).convert("RGBA")
    if image.size != (canvas["w"], canvas["h"]):
        raise RuntimeError(f"{source}: expected {canvas['w']}x{canvas['h']} canvas, found {image.size}")
    bounds = image.getchannel("A").getbbox()
    if bounds is None:
        raise RuntimeError(f"{source}: image has no visible pixels")
    left = max(0, bounds[0] - padding)
    top = max(0, bounds[1] - padding)
    right = min(image.width, bounds[2] + padding)
    bottom = min(image.height, bounds[3] + padding)
    PIECES_DIR.mkdir(parents=True, exist_ok=True)
    image.crop((left, top, right, bottom)).save(PIECES_DIR / f"{slot}_{variant}.png", "PNG")
    return {"x": left, "y": top, "w": right - left, "h": bottom - top}


def piece_entry(slot: str, variant: str, slot_data: dict, variant_data: dict, rect: dict) -> dict:
    layer = variant_data.get("layer", slot_data["layer"])
    entry = {
        "slot": slot,
        "variant": variant,
        "texture": f"res://art/pieces/{slot}_{variant}.png",
        "grid": variant_data.get("grid", slot_data["grid"]),
        "layer": layer,
        "response_scale": variant_data.get("response_scale", 1.0),
        "traits": variant_data.get("traits", []),
    }
    entry.update(rect)
    if "shading" in variant_data:
        entry["shading"] = variant_data["shading"]["w1"]
    return entry


def main() -> None:
    manifest = json.loads(MANIFEST_PATH.read_text(encoding="utf-8"))
    outfit_name = sys.argv[1] if len(sys.argv) > 1 else manifest["active_outfit"]
    outfit = manifest["outfits"][outfit_name]["variants"]
    canvas, padding = manifest["canvas"], manifest["padding"]
    active, available = [], []
    for slot, slot_data in manifest["slots"].items():
        for variant, variant_data in slot_data["variants"].items():
            rect = trim(slot, variant, variant_data["stages"]["w1"], padding, canvas)
            entry = piece_entry(slot, variant, slot_data, variant_data, rect)
            if isinstance(entry["layer"], dict):
                entry["layer"] = entry["layer"]["w1"]
            available.append(entry)
            if outfit.get(slot, "base") == variant:
                active.append(entry)
    active.sort(key=lambda piece: piece["layer"])
    payload = {"canvas": canvas, "padding": padding, "outfit": outfit_name,
               "pieces": active, "available": available}
    LAYOUT_PATH.write_text(json.dumps(payload, indent=2), encoding="utf-8")
    print(f"Wrote {LAYOUT_PATH}: outfit '{outfit_name}', {len(active)} active pieces, "
          f"{len(available)} variants trimmed to {PIECES_DIR}")


if __name__ == "__main__":
    main()
