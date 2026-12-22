#!/usr/bin/env python3
"""Weight-2 -> weight-3 maps, built the same way as the weight-1 -> weight-2 ones.

    python tools/make_stage3_maps.py

Belly and hips come from make_line_morphs.py. Writes art/morph_maps/<name>_2.png and art/line_maps/belly_lines_3.png. Each stage-2 map is fitted
between the two drawings, then re-expressed on the stage-1 art (the space the meshes live in), so
the two steps chain: stage 3 position = stage 1 position + map 1 + map 2.
Run it again after regenerating any weight-1 -> weight-2 map. Re-pick the chest and bikini points
if those drawings change.
"""
import json

import cv2
import numpy as np

import generate_art_landmarks as art
import make_chest_maps as chest_maps

MARGIN = 140  # how far past the stage-1 rectangle stage-2 art can reach
def pairs(text):
    """'x2 y2 x3 y3; ...' in canvas pixels, screen-left side."""
    values = [tuple(map(float, p.split())) for p in text.split(";") if p.strip()]
    return [((a, b), (c, d)) for a, b, c, d in values]


# Bare chest: outline anchors in order, shoulder -> outermost -> bottom -> cleft bottom.
CHEST_ANCHORS = pairs("1035 1095 1040 1098; 915 1310 868 1350; 1100 1492 1085 1520; 1297 1355 1299 1365")
# Top edge, the lower shading edge and the cleft.
CHEST_INNER = pairs(
    "1080 1076 1080 1072; 1150 1061 1150 1061; 1200 1072 1200 1072; 1260 1095 1260 1090;"
    "930 1222 915 1222; 985 1255 975 1255; 1030 1275 1030 1277; 1125 1298 1130 1300;"
    "1200 1306 1200 1307; 1285 1313 1285 1313;"
    "1282 1135 1245 1085; 1298 1200 1298 1212; 1298 1280 1299 1280")
# Bikini top outline anchors: shoulder -> outermost -> side notch -> bottom -> cleft end.
BIKINI_ANCHORS = pairs(
    "1040 1095 1040 1095; 897 1290 843 1245; 975 1387 958 1365; 1100 1485 1095 1497; 1285 1400 1295 1390")
# Cup edges, band, top edge and cleft.
BIKINI = pairs(
    "1033 1203 1040 1170; 1000 1245 996 1237; 985 1285 978 1288; 972 1335 962 1343;"
    "1048 1208 1054 1190; 1065 1265 1062 1260; 1080 1320 1082 1315; 1093 1365 1104 1355; 1100 1402 1128 1382;"
    "1010 1405 1000 1378; 1050 1415 1050 1387; 1150 1410 1150 1382; 1200 1413 1200 1383; 1300 1413 1300 1384;"
    "1150 1062 1150 1050; 1260 1095 1260 1095;"
    "1280 1115 1255 1090; 1298 1180 1298 1168; 1298 1280 1299 1280; 1298 1360 1299 1360")
# Strap centre line, top to cup.
STRAP = ([(1196, 873), (1140, 955), (1100, 1030), (1070, 1095), (1048, 1150), (1039, 1197)],
         [(1196, 873), (1150, 955), (1115, 1030), (1085, 1095), (1062, 1140), (1048, 1170)])


def outline_pairs(first, second, anchors, samples=14):
    """Matches the two silhouettes by arc length between neighbouring anchors."""
    contours = []
    for image in (first, second):
        mask = np.ascontiguousarray((image[..., 3] > 128).astype(np.uint8))
        found = cv2.findContours(mask, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_NONE)[0]
        contours.append(max(found, key=len)[:, 0].astype(float))
    result = []
    for start, end in zip(anchors, anchors[1:]):
        runs = []
        for k, contour in enumerate(contours):
            a, b = (int(np.hypot(*(contour - p[k]).T).argmin()) for p in (start, end))
            n = len(contour)
            step = (b - a + n // 2) % n - n // 2
            runs.append([contour[(a + round(step * t)) % n] for t in np.linspace(0, 1, samples)[:-1]])
        result += [(tuple(p), tuple(q)) for p, q in zip(*runs)]
    return result


def both_sides(points):
    left = [p for p in points if p[0][0] < chest_maps.MIRROR_X - 4]
    return left + chest_maps.reflect(left)


def strap_points(first, second):
    result = []
    lines = [np.array(c, float) for c in STRAP]
    for t in np.linspace(0.0, 0.96, 24):
        found = []
        for image, line in zip((first, second), lines):
            y = int(round(line[0, 1] + 4 + t * (line[-1, 1] - line[0, 1] - 4)))
            found.append((y, chest_maps.strap_edges(image, y, np.interp(y, line[:, 1], line[:, 0]))))
        (y2, e2), (y3, e3) = found
        if e2 and e3:
            result += [((e2[0], y2), (e3[0], y3)), ((e2[1], y2), (e3[1], y3))]
    return result


def expand(rect):
    x0, y0 = max(0, rect["x"] - MARGIN), max(0, rect["y"] - MARGIN)
    return {"x": x0, "y": y0, "w": min(art.CANVAS_WIDTH, rect["x"] + rect["w"] + MARGIN) - x0,
            "h": min(art.CANVAS_HEIGHT, rect["y"] + rect["h"] + MARGIN) - y0}


def decode(name, rect):
    image = cv2.imread(str(art.OUTPUT / f"{name}.png"), cv2.IMREAD_UNCHANGED)
    if image is None or image.shape[:2] != (rect["h"], rect["w"]):
        raise ValueError(f"{name}: stage 1 -> 2 map is missing or does not match the art rectangle")
    return (image[:, :, [2, 1]].astype(np.float32) - 128.0) * 0.8


def chain(name, rect, step_1, field, big, out_name=None):
    """Samples the w2 -> w3 field (defined over `big`) where step_1 puts each stage-1 pixel."""
    gx, gy = np.meshgrid(np.arange(rect["w"]), np.arange(rect["h"]))
    result = cv2.remap(field.astype(np.float32),
                       (gx + rect["x"] - big["x"] + step_1[..., 0]).astype(np.float32),
                       (gy + rect["y"] - big["y"] + step_1[..., 1]).astype(np.float32),
                       cv2.INTER_LINEAR, borderMode=cv2.BORDER_REPLICATE)
    print(f"{out_name or name + '_2'}: {rect['w']}x{rect['h']}, max shift {np.abs(result).max():.1f} px")
    art.write_map(out_name or f"{name}_2", np.clip(result, -94.0, 94.0))


def line_map(path, out):
    """Python copy of tools/generate_line_maps.gd."""
    image = art.read_image(path)
    b, g, r, a = (image[..., i] / 255.0 for i in range(4))
    solid = a >= 0.5
    inner = cv2.erode(solid.astype(np.uint8), cv2.getStructuringElement(cv2.MORPH_CROSS, (3, 3)),
                      borderType=cv2.BORDER_CONSTANT, borderValue=0).astype(bool)
    ink = ~inner | (0.2126 * r + 0.7152 * g + 0.0722 * b < 0.45)
    crop = (~ink[1450:2010, 900:1700]).astype(np.uint8)
    distance = cv2.distanceTransform(crop, cv2.DIST_L2, 3)
    cv2.imwrite(str(out), np.rint(np.sqrt(np.clip(distance / 256.0, 0, 1)) * 255).astype(np.uint8))


def main():
    layout = json.loads((art.ART / "layout.json").read_text(encoding="utf-8"))
    rects = {e["slot"]: e for e in layout["available"] if e["variant"] == "base"}

    def part(slot, stage):
        return art.read_image(art.ART / "parts" / slot / f"{slot}_base_w{stage}.png")

    def garment(folder, piece, stage):
        return art.read_image(art.ART / "clothing" / folder / f"{piece}_w{stage}.png")

    for slot in ["torso", "leg_right", "leg_left"]:
        rect, big = rects[slot], expand(rects[slot])
        second, third = part(slot, 2), part(slot, 3)
        field = art.leg_map(second, third, big)
        chain(slot, rect, decode(slot, rect), field, big)

    rect = art.trimmed_rect(garment("jeanshorts", "hips", 1))
    big = expand(rect)
    field = art.clothing_map(garment("jeanshorts", "hips", 2), garment("jeanshorts", "hips", 3), big)
    chain("jeanshorts", rect, decode("jeanshorts", rect), field, big)

    rect, big = rects["chest"], expand(rects["chest"])
    second, third = part("chest", 2), part("chest", 3)
    outline = outline_pairs(second, third, CHEST_ANCHORS)
    step_1 = decode("chest", rect)
    chain("chest", rect, step_1, chest_maps.fit(both_sides(outline + CHEST_INNER), big), big)
    # Clothing follows silhouette growth only; chest_follow is where stage 1 lands for it.
    chain("chest_follow", rect, step_1, chest_maps.fit(both_sides(outline), big), big, "chest_follow_2")

    rect = art.trimmed_rect(garment("bikinitop", "chest", 1))
    big = expand(rect)
    second, third = garment("bikinitop", "chest", 2), garment("bikinitop", "chest", 3)
    points = both_sides(outline_pairs(second, third, BIKINI_ANCHORS, 18) + BIKINI
                        + strap_points(second, third))
    chain("bikinitop_chest", rect, decode("bikinitop_chest", rect), chest_maps.fit(points, big), big)

    line_map(art.ART / "parts" / "belly" / "belly_base_w3.png", art.ART / "line_maps" / "belly_lines_3.png")


if __name__ == "__main__":
    main()
