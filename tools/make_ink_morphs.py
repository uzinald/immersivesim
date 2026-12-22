#!/usr/bin/env python3
"""Line-art morph data for every staged drawing except the belly (see make_line_morphs.py).

    python tools/make_ink_morphs.py [name ...]     (run LAST: after make_line_morphs, make_stage3_maps)

For each drawing: starts from the existing shape maps, snaps them so ink lands on ink, then writes
the refined morph_maps/<name>{,_2}.png and art/ink/<name>.png + an entry in art/ink/meta.json.
Ink that finds a partner is blended as one line; ink that does not tapers in or out. Flat hard-edged
colour bands ("tones") are blended by their edge so they do not show twice.

Atlas cells (5 x 2): colour w1 w2 w3, shape w1 w2, / shape w3, lines 1>2 from, to, lines 2>3 from, to.
colour (RGBA): ink and tones painted out, alpha = line brightness. shape (RGBA): silhouette distance, edge softness, tone 1, tone 2.
lines (RGBA): paired distance, paired half width, unpaired distance, unpaired half width.
"""
import json
import sys

import cv2
import numpy as np
from scipy.spatial import cKDTree
from skimage.morphology import skeletonize

import generate_art_landmarks as art
import make_chest_maps as chest_maps
import make_line_morphs as belly_morphs
import make_stage3_maps as chain_maps

INK_OUT = art.ART / "ink"
CELLS = (5, 2)
# Tones are exact flat colours (B, G, R) in the art; tone 1 also covers every darker tone on it.
BANDS = [[(138, 152, 224)]]  # B, G, R
PARTS = {
    "torso": {"path": "parts/torso/torso_base_w%d.png", "slot": "torso"},
    "hips": {"path": "parts/hips/hips_base_w%d.png", "slot": "hips"},
    # Only the thigh changes; below `bottom` the three drawings are identical.
    "leg_left": {"path": "parts/leg_left/leg_left_base_w%d.png", "slot": "leg_left", "bottom": 2700},
    "leg_right": {"path": "parts/leg_right/leg_right_base_w%d.png", "slot": "leg_right", "bottom": 2700},
    "chest": {"path": "parts/chest/chest_base_w%d.png", "slot": "chest", "tones": BANDS},
    "jeanshorts": {"path": "clothing/jeanshorts/hips_w%d.png", "ink": 40},  # denim is dark too
    "bikinitop_chest": {"path": "clothing/bikinitop/chest_w%d.png", "ink": 135},  # purple lines
}


# Shorts anchors, stage 2 -> 3, screen-left ("x2 y2 x3 y3"): side outline, both cuff edges,
# waistband top, belt loop, button and fly. Automatic optical flow folded the waistband.
SHORTS = chain_maps.pairs(
    "972 1727 890 1763; 945 1762 872 1802; 930 1775 858 1825; 912 1800 845 1850; 897 1830 830 1875;"
    "882 1890 820 1915; 850 1945 800 1950; 818 2005 793 2012; 880 1975 840 1985; 950 1962 920 1975;"
    "1000 1960 1000 1970; 1100 1975 1100 1988; 1200 2045 1200 2045; 1270 2125 1270 2125;"
    "900 1928 860 1937; 1000 1912 1000 1927; 1180 1980 1180 1985; 1270 2075 1270 2077; 1299 2220 1299 2220;"
    "1000 1778 920 1810; 1050 1813 1000 1835; 1200 1890 1200 1898; 1260 1908 1260 1910; 1299 1914 1299 1914;"
    "1122 1853 1115 1872; 1150 1865 1147 1880; 1100 1935 1095 1940; 1128 1945 1128 1950; 1275 1952 1275 1954")


class Drawing:
    def __init__(self, path, threshold):
        self.image = art.read_image(path)
        lum = self.image[..., :3].astype(np.float32) @ np.float32([0.0722, 0.7152, 0.2126])
        self.ink = (self.image[..., 3] > 40) & (lum < threshold)
        # Lines are thin. A solid dark patch (a deep shadow) stays in the colour.
        solid_dark = cv2.morphologyEx(self.ink.astype(np.uint8), cv2.MORPH_OPEN,
                                      cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (15, 15)))
        self.ink &= ~(cv2.dilate(solid_dark, np.ones((3, 3), np.uint8)) > 0)
        self.lum = lum
        self.depth = cv2.distanceTransform(self.ink.astype(np.uint8), cv2.DIST_L2, 5)
        self.skeleton = np.argwhere(skeletonize(self.ink))[:, ::-1].astype(np.float64)
        self.tree = cKDTree(self.skeleton)
        solid = (self.image[..., 3] > 128).astype(np.uint8)
        depth = cv2.distanceTransform(solid, cv2.DIST_L2, 5)
        at = self.skeleton.astype(int)
        self.outline = depth[at[:, 1], at[:, 0]] < 11
        near = self.tree.query_ball_point(self.skeleton, 7.0)
        self.direction = np.array([np.linalg.svd(self.skeleton[i] - self.skeleton[i].mean(0))[2][0]
                                   if len(i) > 2 else (1.0, 0.0) for i in near])


def sample(field, rect, points):
    x = np.clip(points[:, 0] - rect["x"], 0, rect["w"] - 1.001)
    y = np.clip(points[:, 1] - rect["y"], 0, rect["h"] - 1.001)
    ix, iy = x.astype(int), y.astype(int)
    fx, fy = (x - ix)[:, None], (y - iy)[:, None]
    return (field[iy, ix] * (1 - fx) * (1 - fy) + field[iy, ix + 1] * fx * (1 - fy)
            + field[iy + 1, ix] * (1 - fx) * fy + field[iy + 1, ix + 1] * fx * fy)


def thin_out(points, spacing):
    taken, keep = set(), []
    for i, (x, y) in enumerate(points):
        key = (int(x // spacing), int(y // spacing))
        if key not in taken:
            taken.add(key)
            keep.append(i)
    return np.array(keep, int)


def solve(source, moved, rect, step=4, smoothing=0.3):
    """Smoothed thin-plate spline, evaluated on a coarse grid."""
    scale = 100.0

    def kernel(a, b):
        d2 = ((a[:, None, :] - b[None, :, :]) ** 2).sum(-1) / scale ** 2
        return 0.5 * d2 * np.log(np.where(d2 > 0, d2, 1.0))

    n = len(source)
    affine = np.hstack([np.ones((n, 1)), source / scale])
    system = np.zeros((n + 3, n + 3))
    system[:n, :n] = kernel(source, source) + np.eye(n) * smoothing * 1e-1
    system[:n, n:] = affine
    system[n:, :n] = affine.T
    solved = np.linalg.solve(system, np.vstack([moved, np.zeros((3, 2))]))
    xs = rect["x"] + np.arange(0, rect["w"] + step, step)
    ys = rect["y"] + np.arange(0, rect["h"] + step, step)
    coarse = np.empty((len(ys), len(xs), 2), np.float32)
    for row, y in enumerate(ys):
        query = np.stack([xs, np.full(len(xs), y)], 1).astype(np.float64)
        coarse[row] = kernel(query, source) @ solved[:n] \
            + np.hstack([np.ones((len(xs), 1)), query / scale]) @ solved[n:]
    gx, gy = np.meshgrid(np.arange(rect["w"], dtype=np.float32), np.arange(rect["h"], dtype=np.float32))
    return cv2.remap(coarse, gx / step, gy / step, cv2.INTER_LINEAR)


def refine(first, second, field, rect):
    """Pulls `field` (first -> second, over `rect`) so that first's ink lands on second's ink."""
    inside = ((first.skeleton >= [rect["x"], rect["y"]]).all(1)
              & (first.skeleton < [rect["x"] + rect["w"], rect["y"] + rect["h"]]).all(1))
    points, directions, outline = first.skeleton[inside], first.direction[inside], first.outline[inside]
    grid = np.array([(x, y) for x in range(rect["x"], rect["x"] + rect["w"], 55)
                     for y in range(rect["y"], rect["y"] + rect["h"], 55)], np.float64)
    grid = grid[cKDTree(points).query(grid)[0] > 45]
    # Silhouette edges with no line near them keep the starting shape, or nothing would hold them.
    outlines = cv2.findContours((first.image[..., 3] > 128).astype(np.uint8), cv2.RETR_LIST,
                                cv2.CHAIN_APPROX_NONE)[0]
    edge = np.vstack([c[::18, 0] for c in outlines]).astype(np.float64)
    edge_anchor, grid_anchor = sample(field, rect, edge), sample(field, rect, grid)
    for radius in (26.0, 16.0, 10.0, 7.0):
        target = points + sample(field, rect, points)
        distance, index = second.tree.query(target, distance_upper_bound=radius)
        found = np.isfinite(distance)
        found[found] = outline[found] == second.outline[index[found]]
        found[found] = np.abs((directions[found] * second.direction[index[found]]).sum(1)) > 0.8
        source = points[found]
        moved = second.skeleton[index[found]] - source
        keep = thin_out(source, 14 if len(source) < 9000 else 20)
        free = cKDTree(source).query(edge)[0] > 14  # outline no line is steering
        field = solve(np.vstack([source[keep], grid, edge[free]]),
                      np.vstack([moved[keep], grid_anchor, edge_anchor[free]]), rect)
    return field


def pairing(first, second, field, rect):
    """Which skeleton points of each drawing have a partner under `field`."""
    target = first.skeleton + sample(field, rect, first.skeleton)
    covered = ((first.skeleton >= [rect["x"], rect["y"]]).all(1)
               & (first.skeleton < [rect["x"] + rect["w"], rect["y"] + rect["h"]]).all(1))
    target[~covered] = first.skeleton[~covered]
    paired_first = second.tree.query(target)[0] < 4.5
    paired_second = cKDTree(target).query(second.skeleton)[0] < 4.5
    return paired_first, paired_second


def line_field(drawing, chosen, window):
    """(distance to the nearest chosen stroke, its half width) over `window`."""
    x, y, w, h = window
    points = drawing.skeleton[chosen].astype(int) - [x, y]
    points = points[(points >= 0).all(1) & (points < [w, h]).all(1)]
    line = np.full((h, w), 255, np.uint8)
    line[points[:, 1], points[:, 0]] = 0
    if len(points) == 0:
        return np.full((h, w), 32.0), np.zeros((h, w))
    distance, labels = cv2.distanceTransformWithLabels(line, cv2.DIST_L2, 5, labelType=cv2.DIST_LABEL_PIXEL)
    lookup = np.zeros(labels.max() + 1, np.float32)
    lookup[labels[points[:, 1], points[:, 0]]] = drawing.depth[points[:, 1] + y, points[:, 0] + x]
    half = cv2.GaussianBlur(lookup[labels], (0, 0), 1.0)
    return distance, half


def signed_distance(mask):
    inside = cv2.distanceTransform(mask.astype(np.uint8), cv2.DIST_L2, 5)
    outside = cv2.distanceTransform((~mask).astype(np.uint8), cv2.DIST_L2, 5)
    signed = inside - outside
    return signed - 0.5 * np.sign(signed)


def encode(value, low, high):
    return np.rint(np.clip((value - low) / (high - low), 0, 1) * 255).astype(np.uint8)


def alpha_safe(value, low, high):
    """For the alpha channel: stays above the value where Godot's alpha-border fix rewrites RGB."""
    return np.rint(32 + np.clip((value - low) / (high - low), 0, 1) * 223).astype(np.uint8)


def line_shade(drawing, window, reference):
    """Brightness of the nearest stroke relative to the drawing's usual line (black outline ~0)."""
    x, y, w, h = window
    points = drawing.skeleton.astype(int) - [x, y]
    points = points[(points >= 0).all(1) & (points < [w, h]).all(1)]
    line = np.full((h, w), 255, np.uint8)
    line[points[:, 1], points[:, 0]] = 0
    _, labels = cv2.distanceTransformWithLabels(line, cv2.DIST_L2, 5, labelType=cv2.DIST_LABEL_PIXEL)
    lookup = np.ones(labels.max() + 1, np.float32)
    lum = cv2.blur(np.where(drawing.ink, drawing.lum, 0.0).astype(np.float32), (3, 3)) \
        / np.maximum(cv2.blur(drawing.ink.astype(np.float32), (3, 3)), 1e-3)
    lookup[labels[points[:, 1], points[:, 0]]] = lum[points[:, 1] + y, points[:, 0] + x] / reference
    return cv2.GaussianBlur(lookup[labels], (0, 0), 2.0)


def stage_cells(drawing, window, tones):
    x, y, w, h = window
    image = drawing.image[y:y + h, x:x + w]
    ink, alpha = drawing.ink[y:y + h, x:x + w], image[..., 3]
    hole = (cv2.dilate(ink.astype(np.uint8), np.ones((5, 5), np.uint8)) > 0) | (alpha < 12)
    colour = cv2.inpaint(image[..., :3].copy(), hole.astype(np.uint8), 4, cv2.INPAINT_TELEA)

    bands = []
    for shades in tones:
        mask = np.zeros((h, w), bool)
        for shade in shades:
            mask |= (np.abs(colour.astype(int) - shade) <= 7).all(2)
        mask = cv2.morphologyEx(mask.astype(np.uint8), cv2.MORPH_OPEN, np.ones((3, 3), np.uint8)) > 0
        bands.append(mask)
    if bands:
        cover = cv2.dilate(bands[0].astype(np.uint8), np.ones((5, 5), np.uint8))
        colour = cv2.inpaint(colour, cover, 4, cv2.INPAINT_TELEA)

    solid = alpha > 128
    # Edge softness: how many pixels the alpha ramp takes, copied from the nearest edge pixel.
    a = alpha.astype(np.float32) / 255.0
    slope = np.hypot(cv2.Sobel(a, cv2.CV_32F, 1, 0), cv2.Sobel(a, cv2.CV_32F, 0, 1)) / 8.0
    edge = solid & (cv2.erode(solid.astype(np.uint8), np.ones((3, 3), np.uint8)) == 0)
    softness = np.clip(1.0 / np.maximum(cv2.GaussianBlur(slope, (0, 0), 1.0), 1.0 / 24.0), 1.0, 24.0)
    _, labels = cv2.distanceTransformWithLabels((~edge).astype(np.uint8), cv2.DIST_L2, 5,
                                                labelType=cv2.DIST_LABEL_PIXEL)
    lookup = np.ones(labels.max() + 1, np.float32)
    lookup[labels[edge]] = softness[edge]
    softness = np.where(ink | cv2.dilate(ink.astype(np.uint8), np.ones((9, 9), np.uint8)).astype(bool),
                        1.0, lookup[labels])

    tone = [signed_distance(m) if m.any() else np.full((h, w), -128.0) for m in bands]
    tone += [np.full((h, w), -128.0)] * (2 - len(tone))
    shape = np.dstack([encode(tone[0], -128, 128), encode(softness, 0, 24),
                       encode(signed_distance(solid), -32, 32), alpha_safe(tone[1], -128, 128)])  # BGRA
    return cv2.cvtColor(colour, cv2.COLOR_BGR2BGRA), shape


def line_cell(drawing, paired, window):
    d, half = line_field(drawing, paired, window)
    lone_d, lone_half = line_field(drawing, ~paired, window)
    return np.dstack([encode(lone_d, 0, 32), encode(half, 0, 16), encode(d, 0, 32),
                      alpha_safe(lone_half, 0, 16)])  # BGRA: R, G, B, A = d, half, lone d, lone half


def initial_step_2(name, spec, drawings, big):
    second, third = drawings[1].image, drawings[2].image
    if name == "torso" or name.startswith("leg"):
        return art.leg_map(second, third, big)
    if name == "hips":
        left = chain_maps.outline_pairs(second, third, list(zip(belly_morphs.HIPS[1], belly_morphs.HIPS[2])), 12)
        return chest_maps.fit(belly_morphs.unique(left + chest_maps.reflect(left)), big)
    if name == "jeanshorts":
        # The right cuff tip is not a mirror of the left one.
        points = [p for p in chain_maps.both_sides(SHORTS) if not (p[0][0] > 1760 and p[0][1] > 1990)]
        return chest_maps.fit(points + [((1798.0, 2038.0), (1833.0, 2009.0))], big)
    if name == "chest":
        outline = chain_maps.outline_pairs(second, third, chain_maps.CHEST_ANCHORS)
        return chest_maps.fit(chain_maps.both_sides(outline + chain_maps.CHEST_INNER), big)
    points = chain_maps.outline_pairs(second, third, chain_maps.BIKINI_ANCHORS, 18) + chain_maps.BIKINI \
        + chain_maps.strap_points(second, third)
    return chest_maps.fit(chain_maps.both_sides(points), big)


def initial_step_1(name, drawings, rect):
    """The stage 1 -> 2 starting map, recomputed from the art so reruns give the same result."""
    first, second = drawings[0].image, drawings[1].image
    if name == "torso" or name.startswith("leg"):
        return art.leg_map(first, second, rect)
    if name == "jeanshorts":
        return art.clothing_map(first, second, rect)
    if name == "chest":
        flipped = first[:, ::-1], second[:, ::-1]
        points = chest_maps.snap_outline(chest_maps.CHEST, first, second)
        points += [p for p in chest_maps.reflect(chest_maps.snap_outline(chest_maps.CHEST, *flipped))
                   if p[0][0] > chest_maps.MIRROR_X + 4]
        return chest_maps.fit(points, rect)
    if name == "bikinitop_chest":
        return chest_maps.fit(chest_maps.bikini_points(first, second), rect)
    left = chain_maps.outline_pairs(first, second, list(zip(belly_morphs.HIPS[0], belly_morphs.HIPS[1])), 12)
    return chest_maps.fit(belly_morphs.unique(left + chest_maps.reflect(left)), rect)


def build(name, spec, layout, meta):
    drawings = [Drawing(art.ART / (spec["path"] % s), spec.get("ink", 110)) for s in (1, 2, 3)]
    if "slot" in spec:
        rect = next(e for e in layout["available"] if e["slot"] == spec["slot"] and e["variant"] == "base")
    else:
        rect = art.trimmed_rect(drawings[0].image)
    big = chain_maps.expand(rect)

    step_1 = refine(drawings[0], drawings[1], np.clip(initial_step_1(name, drawings, rect), -94.0, 94.0).astype(np.float32),
                    rect)
    step_1 = np.clip(step_1, -94.0, 94.0)
    step_2 = refine(drawings[1], drawings[2], initial_step_2(name, spec, drawings, big), big)
    if "bottom" in spec:  # fade all movement out before the part of the drawing that never changes
        for field, area in ((step_1, rect), (step_2, big)):
            y = area["y"] + np.arange(area["h"], dtype=np.float32)
            field *= np.clip((spec["bottom"] - 100 - y) / 150.0, 0.0, 1.0)[:, None, None]
    art.write_map(name, step_1)
    chain_maps.chain(name, rect, step_1, step_2, big)

    union = np.maximum.reduce([d.image[..., 3] for d in drawings]) > 0
    ys, xs = np.nonzero(union)
    x0, y0 = max(0, xs.min() - 24), max(0, ys.min() - 24)
    x1, y1 = min(art.CANVAS_WIDTH, xs.max() + 25), min(spec.get("bottom", art.CANVAS_HEIGHT), ys.max() + 25)
    window = (int(x0), int(y0), int(x1 - x0), int(y1 - y0))

    stages = [stage_cells(d, window, spec.get("tones", [])) for d in drawings]
    ink_pixels = drawings[1].image[drawings[1].ink][:, :3]
    b, g, r = (float(v) for v in np.median(ink_pixels, axis=0))
    reference = max(0.0722 * b + 0.7152 * g + 0.2126 * r, 1.0)
    for drawing, (colour, _) in zip(drawings, stages):
        colour[..., 3] = alpha_safe(line_shade(drawing, window, reference), 0, 2)
    lines = []
    for k, (field, area) in enumerate(((step_1, rect), (step_2, big))):
        first, second = drawings[k], drawings[k + 1]
        paired = pairing(first, second, field, area)
        lines += [line_cell(first, paired[0], window), line_cell(second, paired[1], window)]
        in_view = (first.skeleton[:, 1] < y1)
        print(f"{name} step {k + 1}: {100.0 * paired[0][in_view].mean():.0f}% of lines paired")

    cells = [s[0] for s in stages] + [stages[0][1], stages[1][1], stages[2][1]] + lines
    atlas = np.vstack([np.hstack(cells[:5]), np.hstack(cells[5:])])
    cv2.imwrite(str(INK_OUT / f"{name}.png"), atlas)
    meta[name] = {"origin": window[:2], "size": window[2:],
                  "color": [round(v / 255.0, 3) for v in (r, g, b)]}


def main():
    INK_OUT.mkdir(exist_ok=True)
    layout = json.loads((art.ART / "layout.json").read_text(encoding="utf-8"))
    meta_path = INK_OUT / "meta.json"
    meta = json.loads(meta_path.read_text()) if meta_path.exists() else {}
    for name in sys.argv[1:] or PARTS:
        build(name, PARTS[name], layout, meta)
        meta_path.write_text(json.dumps(meta, indent=2) + "\n")


if __name__ == "__main__":
    main()
