#!/usr/bin/env python3
"""Check art/clothing.json against the art manifest, layout and files. Run after editing an item.

    python tools/validate_clothing.py

Exits non-zero if anything is wrong. Warnings (not errors) are printed for things that will work
but probably aren't intended, such as weight-2 art without a landmark map.
"""

import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ART = ROOT / "art"
TEXTURE_KEYS = ["next_art", "landmark_map", "height_map", "reveal_map", "shading", "next_shading",
                "line_first", "line_next", "next_texture",
                "next_art_2", "landmark_map_2", "next_shading_2", "line_third", "next_texture_2"]
WEIGHT_SLOTS = {"torso", "chest", "belly", "hips", "leg_right", "leg_left", "arm_right", "arm_left",
                "neck", "head"}
errors: list[str] = []
warnings: list[str] = []


def exists(path: str) -> bool:
    return (ROOT / path.removeprefix("res://")).is_file()


def check_layer(where: str, spec, parts: set[str]) -> None:
    if spec is None or isinstance(spec, (int, float)):
        return
    if not isinstance(spec, dict):
        errors.append(f"{where}: layer must be a number or an object")
        return
    if "w1" in spec or "w2" in spec or "w3" in spec:
        for stage in ("w1", "w2", "w3"):
            if stage in spec:
                check_layer(f"{where}.{stage}", spec[stage], parts)
        return
    for key in ("above", "below"):
        if key in spec and spec[key] not in parts:
            errors.append(f"{where}: unknown part '{spec[key]}' in layer.{key}")
    if not ({"above", "below"} & set(spec)):
        errors.append(f"{where}: layer object needs 'above' or 'below'")


def main() -> int:
    data = json.loads((ART / "clothing.json").read_text(encoding="utf-8"))
    manifest = json.loads((ART / "manifest.json").read_text(encoding="utf-8"))
    layout = json.loads((ART / "layout.json").read_text(encoding="utf-8"))
    slots = set(data.get("slots", []))
    available = {(e["slot"], e["variant"]) for e in layout["available"]}
    parts = {e["slot"] for e in layout["pieces"]}
    claimed: dict[str, str] = {}
    for item_id, item in data.get("items", {}).items():
        where = f"item '{item_id}'"
        for slot in item.get("slots", []):
            if slot not in slots:
                errors.append(f"{where}: unknown slot '{slot}'")
        if not item.get("slots"):
            errors.append(f"{where}: needs at least one slot")
        if item.get("default_equipped"):
            for slot in item.get("slots", []):
                if slot in claimed:
                    errors.append(f"{where}: default_equipped slot '{slot}' already taken by '{claimed[slot]}'")
                claimed[slot] = item_id
        for index, piece in enumerate(item.get("pieces", [])):
            at = f"{where} piece {index}"
            kind = piece.get("kind")
            check_layer(at, piece.get("layer"), parts)
            if kind == "replace":
                target, variant = piece.get("target"), piece.get("variant", item_id)
                if (target, variant) not in available:
                    errors.append(f"{at}: no variant '{variant}' for part '{target}' in layout.json "
                                  "(add it to art/manifest.json, run tools/prepare_pieces.py)")
                    continue
                entry = manifest["slots"][target]["variants"][variant]
                has_w2 = "w2" in entry.get("stages", {}) or "next_art" in piece
                convention = f"res://art/morph_maps/{target}_{variant}.png"
                has_map = "landmark_map" in piece or exists(convention)
                if has_w2 and not has_map:
                    warnings.append(f"{at}: weight-2 art but no landmark map; run "
                                    f"python tools/make_variant_maps.py {target} {variant}")
                if has_map and not has_w2:
                    warnings.append(f"{at}: landmark map but no weight-2 art")
                if target in ("leg_right", "leg_left", "belly") and not has_w2:
                    warnings.append(f"{at}: {target} has no weight-2 art, so it will not change with weight")
            elif kind == "overlay":
                if "stage" in piece:
                    warnings.append(f"{at}: 'stage' makes art snap at the halfway weight; use one "
                                    "overlay with next_texture and landmark_map")
                if not piece.get("texture"):
                    errors.append(f"{at}: overlay needs a texture")
                elif not exists(piece["texture"]):
                    errors.append(f"{at}: missing texture {piece['texture']}")
                if piece.get("next_texture") and not piece.get("landmark_map"):
                    warnings.append(f"{at}: next_texture without landmark_map; the overlay will not morph")
                if piece.get("landmark_map") and not piece.get("next_texture"):
                    warnings.append(f"{at}: landmark_map without next_texture")
                source = piece.get("weights", {}).get("from", "torso")
                if source not in WEIGHT_SLOTS:
                    errors.append(f"{at}: weights.from '{source}' must be one of {sorted(WEIGHT_SLOTS)}")
                for follow in ([piece["follow"]] if isinstance(piece.get("follow"), dict) else piece.get("follow", [])):
                    if follow.get("part") not in parts:
                        errors.append(f"{at}: follow.part '{follow.get('part')}' is not a body part")
                slack = piece.get("slack", {}).get("up", 0.0)
                if not isinstance(slack, (int, float)) or not 0.0 <= slack <= 1.0:
                    errors.append(f"{at}: slack.up must be a number from 0 to 1")
                pin = piece.get("weights", {}).get("pin")
                if pin and pin.get("edge", "top") not in ("top", "bottom", "left", "right"):
                    errors.append(f"{at}: pin.edge must be top, bottom, left or right")
            else:
                errors.append(f"{at}: kind must be 'replace' or 'overlay'")
            for key in TEXTURE_KEYS:
                if key in piece and not exists(piece[key]):
                    errors.append(f"{at}: missing file for {key}: {piece[key]}")
    for message in warnings:
        print("warning:", message)
    for message in errors:
        print("error:", message)
    print(f"{len(data.get('items', {}))} items checked, {len(errors)} errors, {len(warnings)} warnings.")
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main())
