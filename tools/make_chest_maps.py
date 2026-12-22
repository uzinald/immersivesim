#!/usr/bin/env python3
"""Weight-1 -> weight-2 maps for the bare chest and the bikini top.

    python tools/make_chest_maps.py

Optical flow loses thin lines that move over another surface (straps), which shows as a double
image mid-transition. These maps are instead fitted (thin-plate spline) to matching points picked
on both drawings. Re-pick the points if either drawing changes.
Writes art/morph_maps/chest.png, chest_follow.png and bikinitop_chest.png.
"""
import json

import cv2
import numpy as np

import generate_art_landmarks as art

MIRROR_X = 1300.0  # mirror axis in canvas pixels (column c <-> 2599 - c in the drawings)
SMOOTHING = 3.0
# Screen pixels per canvas pixel of the reference crops the points were read from.
CHEST_SCALE = 2 * 1486 / 1720
BIKINI_SCALE = 3 * 1070 / 1290


def pairs(text):
    """'x1 y1 x2 y2; ...' in crop pixels."""
    return [tuple(map(float, p.split())) for p in text.split(";") if p.strip()]


def to_canvas(points, origin, scale, second_panel_x=0.0):
    ox, oy = origin
    return [((ox + a / scale, oy + b / scale), (ox + (c - second_panel_x) / scale, oy + d / scale))
            for a, b, c, d in points]


# Bare chest: picked on crops at (880, 1040); stage-2 x is offset by the side panel.
CHEST = to_canvas(pairs(
    # outline, shoulder to cleft bottom
    "307 100 1022 88; 290 122 1000 105; 255 140 965 130; 210 200 900 195; 170 265 845 285; 135 345 815 355;"
    "120 400 802 430; 117 460 803 480; 125 530 810 555; 145 585 830 620; 175 640 860 670;"
    "225 690 910 720; 290 725 980 755; 360 755 1050 775; 430 765 1120 783; 510 757 1220 772;"
    "580 725 1300 740; 640 680 1370 690; 685 635 1415 640; 710 590 1450 590; 726 535 1468 538;"
    # top edge
    "400 55 1130 52; 480 43 1215 37; 600 75 1335 72; 700 102 1440 100;"
    # upper and lower shading edges
    "255 160 1025 172; 350 190 1110 188; 470 220 1220 200; 590 236 1330 208; 700 228 1440 212;"
    "135 375 838 312; 210 455 920 365; 290 515 1000 405; 390 558 1170 450; 520 583 1310 465;"
    "650 590 1390 468;"
    # cleft
    "690 130 1432 125; 715 200 1458 200; 726 300 1468 300; 726 420 1468 420"), (880, 1040), CHEST_SCALE, 860 * CHEST_SCALE / 2)

# Bikini: picked on crops at (880, 1050) of the mirrored drawings, so this is the screen-right side.
BIKINI_RIGHT = to_canvas(pairs(
    "403 410 379 382; 440 420 413 390;"
    "355 465 325 440; 305 550 275 535; 280 630 245 620; 268 700 228 700; 268 770 225 770;"
    "278 843 235 833; 475 505 440 465; 515 605 468 560; 548 700 500 680; 580 800 525 780;"
    "603 893 543 877; 340 885 310 880; 440 915 400 903; 540 930 500 912; 610 925 550 906;"
    "700 905 650 887; 850 912 850 890; 945 912 945 889; 1046 911 1046 888;"
    "700 937 650 915; 850 943 850 920; 945 942 945 920; 1046 941 1046 919;"
    "385 435 360 408; 498 578 460 548; 345 488 320 460; 548 715 502 695; 308 565 275 548;"
    "285 632 250 630; 598 882 540 862; 270 735 230 730; 455 915 412 900;"
    "440 775 395 757; 475 795 430 775; 513 772 467 757;"
    "435 125 405 95; 370 192 335 165; 300 255 250 222; 240 330 170 300; 195 400 115 385;"
    "165 470 75 460; 148 550 52 540; 145 620 48 600; 155 690 62 670; 175 740 92 725;"
    "205 775 140 773; 260 810 225 815; 285 860 250 860; 300 915 280 935; 350 965 340 1000;"
    "420 1010 430 1047; 500 1040 520 1065; 620 1063 610 1072; 700 1055 700 1062;"
    "790 1030 790 1032; 880 975 880 975; 945 925 950 920; 1000 850 1005 845;"
    "1025 790 1030 775; 1044 720 1044 715;"
    "315 252 295 193; 500 283 460 255; 600 295 600 275; 750 315 750 298; 900 332 900 308;"
    "1046 352 1046 307; 165 505 72 481; 290 592 260 565; 700 690 700 637; 870 697 870 639;"
    "1046 697 1046 638; 685 37 690 27; 850 75 850 70; 1000 118 1000 115;"
    "993 160 995 160; 1030 250 1030 250; 1044 330 1044 320; 1044 500 1044 500"), (880, 1050), BIKINI_SCALE)

# Strap centre line in crop pixels (stage 1, stage 2), on the same mirrored drawings.
STRAP_RIGHT = ([(522, 0), (490, 90), (455, 200), (432, 300), (420, 410)],
               [(525, 0), (490, 80), (450, 180), (415, 280), (397, 385)])


def strap_edges(image, y, x_guess):
    """Outer pixels of the strap's purple outline near x_guess on row y."""
    x0 = int(x_guess) - 16
    row = image[y, x0:x0 + 33].astype(int)  # BGRA
    b, g, r, a = row.T
    if y < 1055:  # nothing but the strap up here
        found = np.flatnonzero(a > 128)
    else:
        found = np.flatnonzero((r < 190) & (b - g > 8) & (a > 128))
    return (x0 + found[0], x0 + found[-1]) if found.size else None


def strap_pairs(first, second, centres):
    lines = [np.array(c) / BIKINI_SCALE + (880, 1050) for c in centres]
    top = 872.0
    for i, line in enumerate(lines):
        # Extend up to the top of the strap by following the drawn pixels.
        xs, ys = list(line[:, 0]), list(line[:, 1])
        for y in range(1045, int(top) - 1, -5):
            found = np.flatnonzero(image_alpha(first if i == 0 else second, y, xs[0]))
            if found.size:
                xs.insert(0, int(xs[0]) - 16 + float(found.mean()))
                ys.insert(0, float(y))
        lines[i] = (np.array(xs), np.array(ys))
    result = []
    for t in np.linspace(0.0, 0.96, 24):
        points = []
        for image, (xs, ys) in zip((first, second), lines):
            y = int(round(top + t * (ys[-1] - top)))
            points.append((y, strap_edges(image, y, np.interp(y, ys, xs))))
        (y1, e1), (y2, e2) = points
        if e1 and e2:
            result += [((e1[0], y1), (e2[0], y2)), ((e1[1], y1), (e2[1], y2))]
    return result


def image_alpha(image, y, x):
    return image[y, int(x) - 16:int(x) + 17, 3] > 128


def snap_outline(points, first, second, reach=7.0):
    """Puts picks that lie on the silhouette exactly on it, and fills the gaps between neighbouring
    ones by arc length, so the ink outline lands on itself mid-transition."""
    contours = []
    for image in (first, second):
        mask = np.ascontiguousarray((image[..., 3] > 128).astype(np.uint8))
        found = cv2.findContours(mask, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_NONE)[0]
        contours.append(max(found, key=len)[:, 0].astype(float))
    hits = []
    for pair in points:
        hit = []
        for point, contour in zip(pair, contours):
            distance = np.hypot(*(contour - point).T)
            hit.append(int(distance.argmin()) if distance.min() <= reach else None)
        hits.append(None if None in hit else hit)
    result = [pair if hit is None else tuple(tuple(c[k]) for c, k in zip(contours, hit))
              for pair, hit in zip(points, hits)]
    for a, b in zip(hits, hits[1:]):
        if a is None or b is None:
            continue
        arcs = []
        for k, contour in enumerate(contours):
            n = len(contour)
            step = (b[k] - a[k] + n // 2) % n - n // 2  # the short way round
            arcs.append([contour[(a[k] + round(step * t)) % n] for t in (0.25, 0.5, 0.75)])
            if abs(step) > 250:
                arcs = None
                break
        if arcs:
            result += [(tuple(p), tuple(q)) for p, q in zip(*arcs)]
    return result


def reflect(points):
    return [((2 * MIRROR_X - x1, y1), (2 * MIRROR_X - x2, y2)) for (x1, y1), (x2, y2) in points]


def bikini_points(first, second):
    # Mirror about the same axis the points were picked on (column c <-> 2599 - c). Only the
    # screen-right side is picked; the same points mirrored back drive the screen-left side.
    flipped = first[:, ::-1], second[:, ::-1]
    right = snap_outline(BIKINI_RIGHT, *flipped) + strap_pairs(*flipped, STRAP_RIGHT)
    return ([p for p in right if p[0][0] < MIRROR_X - 4]
            + [p for p in reflect(right) if p[0][0] > MIRROR_X + 4])


def mirrored(points):
    result = list(points)
    for (x1, y1), (x2, y2) in points:
        if x1 < MIRROR_X - 4:
            result.append(((2 * MIRROR_X - x1, y1), (2 * MIRROR_X - x2, y2)))
    return result


def fit(points, rect):
    source = np.array([p[0] for p in points], np.float64)
    moved = np.array([p[1] for p in points], np.float64) - source
    scale = 100.0

    def kernel(a, b):
        d2 = ((a[:, None, :] - b[None, :, :]) ** 2).sum(-1) / scale ** 2
        return 0.5 * d2 * np.log(np.where(d2 > 0, d2, 1.0))

    n = len(source)
    affine = np.hstack([np.ones((n, 1)), source / scale])
    system = np.zeros((n + 3, n + 3))
    system[:n, :n] = kernel(source, source) + np.eye(n) * SMOOTHING * 1e-2
    system[:n, n:] = affine
    system[n:, :n] = affine.T
    solved = np.linalg.solve(system, np.vstack([moved, np.zeros((3, 2))]))
    result = np.empty((rect["h"], rect["w"], 2), np.float32)
    for row in range(rect["h"]):
        query = np.stack([rect["x"] + np.arange(rect["w"]) + 0.5,
                          np.full(rect["w"], rect["y"] + row + 0.5)], 1)
        result[row] = kernel(query, source) @ solved[:n] \
            + np.hstack([np.ones((rect["w"], 1)), query / scale]) @ solved[n:]
    return result


def drawings():
    parts = art.ART / "parts" / "chest"
    top = art.ART / "clothing" / "bikinitop"
    return {
        "chest": (art.read_image(parts / "chest_base_w1.png"), art.read_image(parts / "chest_base_w2.png")),
        "bikinitop_chest": (art.read_image(top / "chest_w1.png"), art.read_image(top / "chest_w2.png")),
    }


def main():
    layout = json.loads((art.ART / "layout.json").read_text(encoding="utf-8"))
    chest_rect = next(e for e in layout["available"] if e["slot"] == "chest" and e["variant"] == "base")
    images = drawings()
    for name, (first, second) in images.items():
        if name == "chest":
            flipped = first[:, ::-1], second[:, ::-1]
            points = snap_outline(CHEST, first, second)
            points += [p for p in reflect(snap_outline(CHEST, *flipped)) if p[0][0] > MIRROR_X + 4]
            rect = chest_rect
        else:
            points, rect = bikini_points(first, second), art.trimmed_rect(first)
        mapping = fit(points, rect)
        # Only the empty corners of the rectangle extrapolate past the encodable range.
        mapping = np.clip(mapping, -94.0, 94.0)
        art.write_map(name, mapping)
        j = [np.gradient(mapping[..., c], axis=a) for c in (0, 1) for a in (1, 0)]
        jacobian = (1 + j[0]) * (1 + j[3]) - j[1] * j[2]
        solid = first[rect["y"]:rect["y"] + rect["h"], rect["x"]:rect["x"] + rect["w"], 3] > 128
        print(f"  folded pixels: {(jacobian[solid] <= 0.05).sum()} of {solid.sum()}")
        print(f"{name}: {len(points)} points, max shift {np.abs(mapping).max():.1f} px")
        preview(name, first, second, rect, mapping)
    # What clothing over the bare chest follows: the growth of the silhouette only, so that the
    # painted shading edges (which travel much further) don't drag the cloth with them.
    outline = mirrored(snap_outline(CHEST[:26], *images["chest"]))
    art.write_map("chest_follow", np.clip(fit(outline, chest_rect), -94.0, 94.0))



def preview(name, first, second, rect, mapping):
    """Stage-2 art pulled back onto stage 1: red = stage-1 lines only, cyan = stage-2 lines only."""
    x, y, w, h = rect["x"], rect["y"], rect["w"], rect["h"]
    gx, gy = np.meshgrid(np.arange(w) + x, np.arange(h) + y)
    pulled = cv2.remap(second, (gx + mapping[..., 0]).astype(np.float32),
                       (gy + mapping[..., 1]).astype(np.float32), cv2.INTER_LINEAR)

    def grey(image):
        a = image[..., 3:4] / 255.0
        return cv2.cvtColor((image[..., :3] * a + 130 * (1 - a)).astype(np.uint8), cv2.COLOR_BGR2GRAY)

    a, b = grey(first[y:y + h, x:x + w]), grey(pulled)
    cv2.imwrite(f"/tmp/{name}_diff.png", np.dstack([a, a, b]))


if __name__ == "__main__":
    main()
