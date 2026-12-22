#!/usr/bin/env python3
"""Generate the weight-1 -> weight-2 correspondence maps used by the artwork transition.

    py -3.12 tools/generate_art_landmarks.py [--only belly torso hips leg_right leg_left clothing reveal]

Reads the current art from art/manifest.json, art/layout.json and art/clothing.json and writes:
  * art/morph_maps/<slot>.png for base body parts that have w1 and w2 stages
  * art/morph_maps/<map>.png for clothing pieces with w1/w2 art and a landmark_map
  * art/morph_maps/<reveal>.png for clothing pieces with reveal_map
Run tools/prepare_pieces.py first so art/layout.json has the current rectangles.
"""

import argparse
import json
from pathlib import Path

import cv2
import numpy as np


ROOT = Path(__file__).resolve().parent.parent
ART = ROOT / "art"
OUTPUT = ART / "morph_maps"
CANVAS_WIDTH = 2600
CANVAS_HEIGHT = 3600
MAX_DISPLACEMENT = 96.0
PADDING = 2


def res_path(path: str) -> Path:
    return ROOT / path.removeprefix("res://")


def read_image(path: Path) -> np.ndarray:
    image = cv2.imdecode(np.fromfile(str(path), dtype=np.uint8), cv2.IMREAD_UNCHANGED)
    if image is None or image.shape != (CANVAS_HEIGHT, CANVAS_WIDTH, 4):
        raise ValueError(f"{path}: expected a 2600x3600 RGBA image")
    return image


def edges(image: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
    alpha = image[:, :, 3] >= 128
    valid = np.flatnonzero(alpha.sum(axis=1) >= 20)
    if valid.size == 0:
        raise ValueError("Artwork has no visible silhouette")
    left = np.argmax(alpha[valid], axis=1)
    right = alpha.shape[1] - 1 - np.argmax(alpha[valid, ::-1], axis=1)
    full_width = np.flatnonzero(right - left >= 450)
    if full_width.size == 0:
        raise ValueError("Artwork has no usable belly silhouette")
    start = full_width[0]
    valid, left, right = valid[start:], left[start:], right[start:]
    rows = np.arange(alpha.shape[0])
    return np.interp(rows, valid, left), np.interp(rows, valid, right)


BELLY_ANCHORS = {
    "source_y": [1495, 1550, 1630, 1756, 1850, 1951],
    "target_y": [1506, 1550, 1630, 1765, 1846, 1930],
    "navel_y": 1756.0, "navel_x": 1306.0, "half": 20.0, "next_left": 39.0, "next_right": 21.0, "shift": -9.0,
}


def belly_map(first: np.ndarray, second: np.ndarray, rect: dict, anchors: dict = BELLY_ANCHORS) -> np.ndarray:
    first_left, first_right = edges(first)
    second_left, second_right = edges(second)
    width, height = rect["w"], rect["h"]
    x = rect["x"] + np.arange(width, dtype=np.float32)
    result = np.empty((height, width, 2), dtype=np.float32)
    source_y, target_y = anchors["source_y"], anchors["target_y"]
    navel_y, navel_x, half = anchors["navel_y"], anchors["navel_x"], anchors["half"]
    left_x, right_x = navel_x - half, navel_x + half
    for row in range(height):
        y = rect["y"] + row
        mapped_y = np.interp(y, source_y, target_y)
        next_row = int(np.clip(round(mapped_y), 0, CANVAS_HEIGHT - 1))
        left, right = first_left[y], first_right[y]
        next_left, next_right = second_left[next_row], second_right[next_row]
        navel = np.exp(-((y - navel_y) / 32.0) ** 2)
        center = np.clip(navel_x, left + 1.0, right - 1.0)
        next_center = np.clip(center + anchors["shift"] * navel, next_left + 1.0, next_right - 1.0)
        source_points = [left - 1000.0, left, center, right, right + 1000.0]
        target_points = [next_left - 1000.0, next_left, next_center, next_right, next_right + 1000.0]
        if navel > 0.01 and left < left_x and right > right_x:
            normal_left = np.interp(left_x, source_points, target_points)
            normal_right = np.interp(right_x, source_points, target_points)
            source_points = [left - 1000.0, left, left_x, center, right_x, right, right + 1000.0]
            target_points = [
                next_left - 1000.0, next_left,
                normal_left * (1.0 - navel) + (navel_x - anchors["next_left"]) * navel,
                next_center,
                normal_right * (1.0 - navel) + (navel_x + anchors["next_right"]) * navel,
                next_right, next_right + 1000.0,
            ]
        result[row, :, 0] = np.interp(x, source_points, target_points) - x
        result[row, :, 1] = mapped_y - y
    return result


def clothing_map(first: np.ndarray, second: np.ndarray, rect: dict) -> np.ndarray:
    margin = 96
    x0 = max(0, rect["x"] - margin)
    y0 = max(0, rect["y"] - margin)
    x1 = min(CANVAS_WIDTH, rect["x"] + rect["w"] + margin)
    y1 = min(CANVAS_HEIGHT, rect["y"] + rect["h"] + margin)

    def grayscale(image: np.ndarray) -> np.ndarray:
        region = image[y0:y1, x0:x1]
        alpha = region[:, :, 3:4].astype(np.float32) / 255.0
        composite = (region[:, :, :3] * alpha + 225.0 * (1.0 - alpha)).astype(np.uint8)
        return cv2.cvtColor(composite, cv2.COLOR_BGR2GRAY)

    flow = cv2.DISOpticalFlow_create(cv2.DISOPTICAL_FLOW_PRESET_MEDIUM)
    flow.setFinestScale(0)
    result = flow.calc(grayscale(first), grayscale(second), None)
    # Raw flow is noisy along edges, which shows as speckles mid-morph.
    result = cv2.GaussianBlur(result, (0, 0), 4.0)
    left, top = rect["x"] - x0, rect["y"] - y0
    return result[top:top + rect["h"], left:left + rect["w"]]


def leg_map(first: np.ndarray, second: np.ndarray, rect: dict) -> np.ndarray:
    silhouettes = []
    for image in (first, second):
        alpha = image[:, :, 3] >= 128
        rows = np.flatnonzero(alpha.sum(axis=1) >= 20)
        if rows.size == 0:
            raise ValueError("Artwork has no visible silhouette")
        left = np.argmax(alpha[rows], axis=1)
        right = alpha.shape[1] - 1 - np.argmax(alpha[rows, ::-1], axis=1)
        y = np.arange(CANVAS_HEIGHT)
        silhouettes.append((np.interp(y, rows, left), np.interp(y, rows, right)))

    first_left, first_right = silhouettes[0]
    next_left, next_right = silhouettes[1]
    x = rect["x"] + np.arange(rect["w"], dtype=np.float32)
    result = np.zeros((rect["h"], rect["w"], 2), dtype=np.float32)
    for row in range(rect["h"]):
        y = rect["y"] + row
        left, right = first_left[y], first_right[y]
        fraction = np.clip((x - left) / max(right - left, 1.0), 0.0, 1.0)
        result[row, :, 0] = (next_left[y] - left) * (1.0 - fraction) \
            + (next_right[y] - right) * fraction
    result[:, :, 0] = cv2.GaussianBlur(result[:, :, 0], (0, 0), 5.0)
    result[:, :, 0] = np.clip(result[:, :, 0], -(MAX_DISPLACEMENT - 2.0), MAX_DISPLACEMENT - 2.0)
    return result


def write_map(name: str, displacement: np.ndarray) -> None:
    if not np.isfinite(displacement).all():
        raise ValueError(f"{name}: landmark mapping contains non-finite values")
    if np.max(np.abs(displacement)) >= MAX_DISPLACEMENT:
        raise ValueError(f"{name}: landmark displacement exceeds the map range")
    encoded = np.zeros((*displacement.shape[:2], 4), dtype=np.uint8)
    encoded[:, :, :2] = np.rint(displacement * 1.25 + 128.0).astype(np.uint8)
    encoded[:, :, 2:] = 255
    success, data = cv2.imencode(".png", cv2.cvtColor(encoded, cv2.COLOR_RGBA2BGRA))
    if not success:
        raise RuntimeError(f"Could not encode landmark map for {name}")
    data.tofile(str(OUTPUT / f"{name}.png"))


def write_reveal(belly: np.ndarray, shorts: np.ndarray, rect: dict, name: str = "belly_reveal") -> None:
    columns = np.arange(rect["x"], rect["x"] + rect["w"])
    belly_alpha = belly[rect["y"]:rect["y"] + rect["h"], columns, 3] >= 128
    shorts_alpha = shorts[rect["y"]:rect["y"] + rect["h"], columns, 3] >= 128
    bottom = rect["h"] - 1 - np.argmax(belly_alpha[::-1], axis=0)
    bottom = np.where(belly_alpha.any(axis=0), bottom, rect["h"] - 1)
    top = np.argmax(shorts_alpha, axis=0)
    top = np.where(shorts_alpha.any(axis=0), top, bottom)
    top = np.minimum(top, bottom)
    values = np.zeros((1, rect["w"], 4), dtype=np.uint8)
    values[0, :, 0] = np.rint(top / rect["h"] * 255).astype(np.uint8)
    values[0, :, 1] = np.rint(bottom / rect["h"] * 255).astype(np.uint8)
    values[0, :, 2:] = 255
    success, data = cv2.imencode(".png", cv2.cvtColor(values, cv2.COLOR_RGBA2BGRA))
    if not success:
        raise RuntimeError("Could not encode the waistband reveal map")
    data.tofile(str(OUTPUT / f"{name}.png"))


def trimmed_rect(image: np.ndarray) -> dict:
    ys, xs = np.nonzero(image[:, :, 3])
    if xs.size == 0:
        raise ValueError("Artwork has no visible pixels")
    left = max(0, int(xs.min()) - PADDING)
    top = max(0, int(ys.min()) - PADDING)
    right = min(CANVAS_WIDTH, int(xs.max()) + 1 + PADDING)
    bottom = min(CANVAS_HEIGHT, int(ys.max()) + 1 + PADDING)
    return {"x": left, "y": top, "w": right - left, "h": bottom - top}


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--only", nargs="+",
                        choices=["belly", "torso", "hips", "leg_right", "leg_left", "clothing", "reveal"])
    args = parser.parse_args()
    selected = set(args.only) if args.only else {
        "belly", "torso", "hips", "leg_right", "leg_left", "clothing", "reveal"
    }
    manifest = json.loads((ART / "manifest.json").read_text(encoding="utf-8"))
    layout = json.loads((ART / "layout.json").read_text(encoding="utf-8"))
    clothing = json.loads((ART / "clothing.json").read_text(encoding="utf-8"))
    entries = {(e["slot"], e["variant"]): e for e in layout["available"]}
    OUTPUT.mkdir(exist_ok=True)

    for slot in ["belly", "torso", "hips", "leg_right", "leg_left"]:
        if slot not in selected:
            continue
        if slot in ("belly", "hips"):
            print(f"Skipping {slot}: fitted by tools/make_line_morphs.py.")
            continue
        variant_data = manifest["slots"][slot]["variants"]["base"]
        stages = variant_data["stages"]
        if "w1" not in stages or "w2" not in stages:
            print(f"Skipping {slot}: no w2 stage in art/manifest.json.")
            continue
        rect = entries[(slot, "base")]
        first = read_image(res_path(stages["w1"]))
        second = read_image(res_path(stages["w2"]))
        mapping = belly_map(first, second, rect) if slot == "belly" else leg_map(first, second, rect)
        write_map(slot, mapping)
        print(f"Generated {slot} correspondence map ({rect['w']}x{rect['h']}).")

    belly_art = None
    belly_rect = None
    for item_id, item in clothing.get("items", {}).items():
        for piece in item.get("pieces", []):
            first = None
            second = None
            rect = None
            kind = piece.get("kind")
            if kind == "overlay":
                if piece.get("texture"):
                    first = read_image(res_path(piece["texture"]))
                if piece.get("next_texture"):
                    second = read_image(res_path(piece["next_texture"]))
                if first is not None:
                    rect = trimmed_rect(first)
            elif kind == "replace":
                target = piece.get("target")
                variant = piece.get("variant", item_id)
                rect = entries.get((target, variant))
                variant_data = manifest.get("slots", {}).get(target, {}) \
                    .get("variants", {}).get(variant, {})
                stages = variant_data.get("stages", {})
                if rect is not None and stages.get("w1"):
                    first = read_image(res_path(stages["w1"]))
                if stages.get("w2"):
                    second = read_image(res_path(stages["w2"]))
            if "clothing" in selected and first is not None and second is not None \
                    and piece.get("landmark_map") and rect is not None:
                name = Path(piece["landmark_map"]).stem
                if name == "bikinitop_chest":
                    print(f"Skipping {name}: fitted by tools/make_chest_maps.py.")
                    continue
                write_map(name, clothing_map(first, second, rect))
                print(f"Generated {name} correspondence map for {item_id} ({rect['w']}x{rect['h']}).")
            if "reveal" in selected and piece.get("reveal_map") and first is not None:
                if belly_art is None:
                    belly_data = manifest["slots"]["belly"]["variants"]["base"]
                    belly_art = read_image(res_path(belly_data["stages"]["w1"]))
                    belly_rect = entries[("belly", "base")]
                name = Path(piece["reveal_map"]).stem
                write_reveal(belly_art, first, belly_rect, name)
                print(f"Generated {name} waistband reveal map for {item_id}.")


if __name__ == "__main__":
    main()
