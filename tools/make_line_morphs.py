#!/usr/bin/env python3
"""Belly line morphing, and hip maps matched along the outline. All three weights.

    python tools/make_line_morphs.py      (then: python tools/make_stage3_maps.py)

Belly: each ink stroke is traced in every drawing and the maps are fitted to those strokes, so the
same line lands on itself. The shader draws the line from a blended distance field (one crisp line)
and crossfades only the ink-free colour. A stroke missing from a drawing runs along its silhouette
with zero width, so it tapers in. Writes morph_maps/{belly,hips}{,_2}.png and art/ink/belly_ink.png,
an atlas with one row per weight: ink-free base colour, the same with the painted shading, line field.
The waypoints below are hand-picked: re-pick them if the drawings change.
"""
import json

import cv2
import numpy as np
from skimage.graph import route_through_array

import generate_art_landmarks as art
import make_chest_maps as tps
import make_stage3_maps as chain_maps

MIRROR = 2600.0
ORIGIN, SIZE = (848, 1456), (912, 576)  # canvas area of the ink textures; matches the shader
INK_OUT = art.ART / "ink"
SCALE = 4

# Screen-left strokes; mirrored for the right. Each is a list of waypoints per weight.
STROKES = {
    "waist": [[(1056, 1514), (1096, 1652)], [(1038, 1509), (1052, 1648)], [(996, 1495), (1021, 1603)]],
    "side": [[(1083, 1625), (1014, 1752), (1044, 1822)], [(1020, 1614), (968, 1715), (1070, 1833)],
             [(988, 1595), (884, 1740), (1010, 1855)]],
    "crease": [[(1035, 1801), (1044, 1822)], [(1055, 1808), (1072, 1836)], [(980, 1795), (1010, 1855)]],
    "under": [[(1044, 1822), (1300, 1947)], [(1072, 1836), (1300, 1928)], [(1010, 1855), (1299, 1981)]],
}
# Right-hand strokes where the drawing is not a mirror of the left.
RIGHT = {
    ("waist", 0): [(1547, 1496), (1515, 1641)],
    ("side", 0): [(1525, 1622), (1583, 1752), (1553, 1822)],
}
# Drawn but not matched: stage-1 line ends that stick out past the silhouette path.
EXTRA = [[[(1083, 1625), (1012, 1727)], [(1525, 1622), (1589, 1733)]], [], []]
NAVEL = [[(1285, 1759), (1305, 1754), (1325, 1757)], [(1267, 1767), (1295, 1761), (1327, 1768)],
         [(1248, 1784), (1297, 1766), (1354, 1785)]]
# Zero width where the drawing has no such line, even if the path crosses other ink.
HIDDEN = {("crease", 0), ("under", 0)}

# Hips outline: top centre -> start of the side line -> bottom tip -> lower lip -> bottom centre.
HIPS = [[(1300, 1678), (1020, 1710), (855, 2000), (1243, 2080), (1299, 2088)],
        [(1300, 1678), (1026, 1682), (832, 2007), (1243, 2080), (1299, 2087)],
        [(1300, 1680), (978, 1668), (797, 2060), (1243, 2080), (1299, 2087)]]


class Drawing:
    def __init__(self, stage):
        self.image = art.read_image(art.ART / "parts" / "belly" / f"belly_base_w{stage}.png")
        rgb = self.image[..., :3].astype(np.float32)
        self.ink = (self.image[..., 3] > 40) & (rgb @ np.float32([0.0722, 0.7152, 0.2126]) < 110)
        self.solid = self.image[..., 3] > 128
        self.depth = cv2.distanceTransform(self.ink.astype(np.uint8), cv2.DIST_L2, 5)
        # Half a line width inside the silhouette, where a drawn outline would have its centre.
        inner = cv2.erode(self.solid.astype(np.uint8), np.ones((9, 9), np.uint8))
        edge = inner.astype(bool) & ~cv2.erode(inner, np.ones((3, 3), np.uint8)).astype(bool)
        # Cheapest along the middle of a line, then along the silhouette, then across open skin.
        self.cost = np.full(self.ink.shape, 60.0)
        self.cost[edge] = 2.0
        self.cost[self.ink] = 1.0 / np.maximum(self.depth[self.ink], 0.7) ** 2
        self.anchors = np.argwhere(edge | self.ink)[:, ::-1]
        self.ink_anchors = np.argwhere(self.ink)[:, ::-1]

    def snap(self, point):
        # A line tip wins over the silhouette. A waypoint in open skin stays where it was put.
        for anchors in (self.ink_anchors, self.anchors):
            nearest = anchors[((anchors - point) ** 2).sum(1).argmin()]
            if np.hypot(*(nearest - point)) < 14:
                return np.rint(nearest).astype(int)
        return np.rint(point).astype(int)

    def trace(self, waypoints, samples):
        """Returns one evenly spaced list of points per leg between waypoints."""
        points = [self.snap(p) for p in waypoints]
        legs = []
        for a, b in zip(points, points[1:]):
            path = np.array(route_through_array(self.cost, (a[1], a[0]), (b[1], b[0]),
                                                fully_connected=True, geometric=True)[0], float)[:, ::-1]
            run = np.concatenate([[0], np.cumsum(np.hypot(*np.diff(path, axis=0).T))])
            at = np.linspace(0, run[-1], samples)
            legs.append((path, np.stack([np.interp(at, run, path[:, 0]), np.interp(at, run, path[:, 1])], 1)))
        return legs


def trace_all(drawings):
    """Per weight: the dense paths (with visibility) and the matched sample points."""
    paths, samples = [[] for _ in drawings], [[] for _ in drawings]
    for k, drawing in enumerate(drawings):
        for name, weights in STROKES.items():
            for side in (False, True):
                waypoints = [(MIRROR - x, y) if side else (x, y) for x, y in weights[k]]
                if side:
                    waypoints = RIGHT.get((name, k), waypoints)
                for path, points in drawing.trace(waypoints, 14 if name != "crease" else 5):
                    paths[k].append((path, (name, k) in HIDDEN))
                    samples[k] += list(points)
        for waypoints in EXTRA[k]:
            paths[k] += [(path, False) for path, _ in drawing.trace(waypoints, 2)]
        for path, points in drawing.trace(NAVEL[k], 4):
            paths[k].append((path, False))
            samples[k] += list(points)
        # Top edge (under the chest): no ink, it only steers the maps.
        for side in (False, True):
            x, y = STROKES["waist"][k][0]
            start = (MIRROR - x, y) if side else (x, y)
            top = int(np.argmax(drawing.solid[:, 1300]))
            for path, points in drawing.trace([start, (1300, top)], 7):
                samples[k] += list(points)
    return paths, samples


def smoothed(values, reach=4):
    """Moving average along a path; the two ends stay put."""
    padded = np.concatenate([2 * values[:1] - values[reach:0:-1], values,
                             2 * values[-1:] - values[-2:-reach - 2:-1]]) if len(values) > reach else None
    if padded is None:
        return values
    kernel = np.ones(2 * reach + 1) / (2 * reach + 1)
    return np.stack([np.convolve(padded[:, i], kernel, "valid") for i in range(values.shape[1])], 1)


def write_ink(stage, drawing, paths):
    x, y = ORIGIN
    w, h = SIZE
    window = (slice(y, y + h), slice(x, x + w))
    ink, solid = drawing.ink[window], drawing.solid[window]
    # Drawn at SCALE times the size from smoothed paths, so the edges are not stair-stepped.
    line = np.full((h * SCALE, w * SCALE), 255, np.uint8)
    width = np.zeros(line.shape, np.float32)
    for path, hidden in paths:
        ix, iy = path.astype(int).T
        half = np.zeros(len(path)) if hidden else np.where(drawing.ink[iy, ix], drawing.depth[iy, ix], 0.0)
        smooth, half = smoothed(path), smoothed(half[:, None])[:, 0]
        for i in range(len(path) - 1):
            for t in np.linspace(0.0, 1.0, 3 * SCALE):
                px, py = np.rint((smooth[i] * (1 - t) + smooth[i + 1] * t - [x, y] + 0.5) * SCALE - 0.5).astype(int)
                if 0 <= px < w * SCALE and 0 <= py < h * SCALE:
                    line[py, px] = 0
                    width[py, px] = max(width[py, px], half[i] * (1 - t) + half[i + 1] * t)
    distance, labels = cv2.distanceTransformWithLabels(line, cv2.DIST_L2, 5, labelType=cv2.DIST_LABEL_PIXEL)
    lookup = np.zeros(labels.max() + 1, np.float32)
    lookup[labels[line == 0]] = width[line == 0]
    distance, half = (cv2.resize(v, (w, h), interpolation=cv2.INTER_AREA)
                      for v in (distance / SCALE, lookup[labels]))

    covered = ink & (distance <= half + 1.5)
    print(f"weight {stage}: traced strokes cover {100.0 * covered.sum() / max(1, ink.sum()):.1f}% of the ink")

    signed = cv2.distanceTransform(solid.astype(np.uint8), cv2.DIST_L2, 5) \
        - cv2.distanceTransform((~solid).astype(np.uint8), cv2.DIST_L2, 5)
    signed -= 0.5 * np.sign(signed)
    field = np.dstack([np.clip(signed + 32.0, 0, 64) * 255 / 64,  # blue: silhouette
                       np.clip(half, 0, 16) * 255 / 16,           # green: half line width
                       np.clip(distance, 0, 32) * 255 / 32])      # red: distance to stroke
    # Colour with the lines painted out and carried past the silhouette.
    colour = drawing.image[window][..., :3].copy()
    hole = cv2.dilate(ink.astype(np.uint8), np.ones((7, 7), np.uint8)) | (drawing.image[window][..., 3] < 250)
    painted = cv2.inpaint(colour, hole, 4, cv2.INPAINT_TELEA)
    shading = art.read_image(art.ART / "parts" / "belly" / f"belly_base_w{stage}_shading.png")[window]
    alpha = shading[..., 3:].astype(np.float32) / 255.0
    shaded = np.rint(shading[..., :3] * alpha + colour * (1.0 - alpha)).astype(np.uint8)
    shaded = cv2.inpaint(shaded, hole, 4, cv2.INPAINT_TELEA)
    return np.hstack([painted, shaded, np.rint(field).astype(np.uint8)])


def write_maps(name, rect, first_pairs, second_pairs):
    step_1 = np.clip(tps.fit(first_pairs, rect), -94.0, 94.0)
    big = chain_maps.expand(rect)
    art.write_map(name, step_1)
    print(f"{name}: max shift {np.abs(step_1).max():.1f} px")
    chain_maps.chain(name, rect, step_1, tps.fit(second_pairs, big), big)


def main():
    INK_OUT.mkdir(exist_ok=True)
    layout = json.loads((art.ART / "layout.json").read_text(encoding="utf-8"))
    rects = {e["slot"]: e for e in layout["available"] if e["variant"] == "base"}

    drawings = [Drawing(stage) for stage in (1, 2, 3)]
    paths, samples = trace_all(drawings)
    rows = [write_ink(k + 1, drawing, paths[k]) for k, drawing in enumerate(drawings)]
    cv2.imwrite(str(INK_OUT / "belly_ink.png"), np.vstack(rows))
    pairs = [list(zip(map(tuple, samples[k]), map(tuple, samples[k + 1]))) for k in (0, 1)]
    write_maps("belly", rects["belly"], unique(pairs[0]), unique(pairs[1]))

    hips = [art.read_image(art.ART / "parts" / "hips" / f"hips_base_w{s}.png") for s in (1, 2, 3)]
    steps = []
    for k in (0, 1):
        left = chain_maps.outline_pairs(hips[k], hips[k + 1], list(zip(HIPS[k], HIPS[k + 1])), 12)
        steps.append(unique(left + tps.reflect(left)))
    write_maps("hips", rects["hips"], *steps)


def unique(pairs):
    """Drops points that nearly coincide, which would make the curve fit unstable."""
    kept = []
    for a, b in pairs:
        if all((a[0] - c[0]) ** 2 + (a[1] - c[1]) ** 2 > 36 for c, _ in kept):
            kept.append((a, b))
    return kept


if __name__ == "__main__":
    main()
