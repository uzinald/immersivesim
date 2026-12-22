#!/usr/bin/env python3
"""Renders staged parts at in-between weights without Godot.

    python tools/preview_morphs.py out.png [--bikini] [--weights 1,1.5,2,2.5,3] [--only belly,hips]

A copy of the shader maths (ink_morph.gdshaderinc and the belly branch of character_shading) on the
same grid meshes, at rest. It ignores lighting, skinning, touch, the waistband reveal and layer
tricks, and does not prove the shaders compile. Keep it in step when you change those shaders.
"""
import argparse
import json

import cv2
import numpy as np

import generate_art_landmarks as art
import make_stage3_maps as maps

VIEW = (700, 850, 1200, 1600)  # x, y, width, height of the canvas that is rendered
LAYERS = ["torso", "hips", "leg_right", "leg_left", "jeanshorts", "belly", "chest", "bikinitop_chest"]
OVERLAYS = {"jeanshorts": ("clothing/jeanshorts/hips_w%d.png", [16, 10]),
            "bikinitop_chest": ("clothing/bikinitop/chest_w%d.png", [36, 18])}
BACKGROUND = (130, 150, 170)
cache = {}


def load(path):
    if path not in cache:
        cache[path] = cv2.imread(str(art.ART / path), cv2.IMREAD_UNCHANGED)
    return cache[path]


def sample(image, x, y):
    return cv2.remap(image, x.astype(np.float32), y.astype(np.float32), cv2.INTER_LINEAR,
                     borderMode=cv2.BORDER_REPLICATE).astype(np.float32)


def mesh_uv(rect, grid, offset, origin_x, origin_y):
    """Stage-1 canvas position seen at each screen pixel of the warped grid mesh (-1e4 outside)."""
    px = np.full((VIEW[3], VIEW[2]), -1e4, np.float32)
    py = px.copy()
    cols, rows = grid

    def vertex(i, j):
        u = np.array([i / (cols - 1) * rect["w"], j / (rows - 1) * rect["h"]])
        move = offset[int(min(u[1], rect["h"] - 1)), int(min(u[0], rect["w"] - 1))]
        source = u + [rect["x"], rect["y"]]
        return np.float32(source), np.float32(source + move - [origin_x, origin_y])

    for j in range(rows - 1):
        for i in range(cols - 1):
            quad = [vertex(i, j), vertex(i + 1, j), vertex(i + 1, j + 1), vertex(i, j + 1)]
            for tri in ((0, 1, 2), (0, 2, 3)):
                src = np.float32([quad[k][0] for k in tri])
                dst = np.float32([quad[k][1] for k in tri])
                x0, y0 = np.maximum(np.floor(dst.min(0)).astype(int), 0)
                x1, y1 = np.minimum(np.ceil(dst.max(0)).astype(int) + 1, [VIEW[2], VIEW[3]])
                if x1 <= x0 or y1 <= y0:
                    continue
                m = cv2.getAffineTransform(dst - np.float32([x0, y0]), src)
                gx, gy = np.meshgrid(np.arange(x1 - x0), np.arange(y1 - y0))
                mask = np.zeros((y1 - y0, x1 - x0), np.uint8)
                cv2.fillConvexPoly(mask, (dst - [x0, y0]).astype(np.int32), 1)
                for out, row in ((px, m[0]), (py, m[1])):
                    out[y0:y1, x0:x1][mask > 0] = (row[0] * gx + row[1] * gy + row[2])[mask > 0]
    return px, py


def stroke(half_width, distance):
    return np.clip(half_width - distance + 0.5, 0, 1) * np.clip(half_width, 0, 1)


def over(base, colour, alpha):
    return base + (colour - base) * alpha[..., None]


def layer(name, stage_position, layout, manifest, meta):
    """(colour, alpha) of one part; stage_position 0 = stage 1, 2 = stage 3."""
    if name in OVERLAYS:
        path, grid = OVERLAYS[name]
        rect = art.trimmed_rect(load(path % 1))
    else:
        path = f"parts/{name}/{name}_base_w%d.png"
        grid = manifest["slots"][name]["grid"]
        rect = next(e for e in layout["available"] if e["slot"] == name and e["variant"] == "base")
    o1, o2 = maps.decode(name, rect).astype(np.float32), maps.decode(name + "_2", rect).astype(np.float32)
    t1, t2 = min(stage_position, 1.0), max(stage_position - 1.0, 0.0)
    step = 1 if t2 > 0 else 0
    t = t2 if step else t1
    px, py = mesh_uv(rect, grid, o1 * t1 + o2 * t2, VIEW[0], VIEW[1])
    visible = px > -9000
    offsets = lambda m, x, y: sample(m, x - rect["x"], y - rect["y"])

    if name != "belly":  # as ink_source(): solve the source pixel per screen pixel
        tx, ty = np.meshgrid(np.arange(VIEW[2], dtype=np.float32) + VIEW[0],
                             np.arange(VIEW[3], dtype=np.float32) + VIEW[1])
        shift = lambda x, y: offsets(o1, x, y) * t1 + offsets(o2, x, y) * t2
        for _ in range(5):
            m = shift(px, py)
            dx, dy = (shift(px + 6, py) - m) / 6, (shift(px, py + 6) - m) / 6
            ex, ey = px + m[..., 0] - tx, py + m[..., 1] - ty
            a, b, c, d = 1 + dx[..., 0], dy[..., 0], dx[..., 1], 1 + dy[..., 1]
            det = np.maximum(a * d - b * c, 0.3)
            sx, sy = (d * ex - b * ey) / det, (a * ey - c * ex) / det
            limit = np.minimum(1.0, 24.0 / np.maximum(np.hypot(sx, sy), 1e-3))
            px, py = (px - sx * limit).astype(np.float32), (py - sy * limit).astype(np.float32)

    first = offsets(o1, px, py)
    from_x, from_y = px, py
    to_x, to_y = px + first[..., 0], py + first[..., 1]
    if step:
        second = offsets(o2, px, py)
        from_x, from_y = to_x, to_y
        to_x, to_y = to_x + second[..., 0], to_y + second[..., 1]

    if name == "belly":
        atlas, origin, size = load("ink/belly_ink.png"), (848, 1456), (912, 576)

        def cell(column, row, x, y):
            return sample(atlas, np.clip(x - origin[0], 0, size[0] - 1) + column * size[0],
                          np.clip(y - origin[1], 0, size[1] - 1) + row * size[1])

        colour = cell(1, step, from_x, from_y) * (1 - t) + cell(1, step + 1, to_x, to_y) * t
        field = cell(2, step, from_x, from_y) * (1 - t) + cell(2, step + 1, to_x, to_y) * t  # BGR
        line = stroke(field[..., 1] * 16 / 255, field[..., 2] * 32 / 255)
        colour = over(colour, np.float32([46, 28, 33]), line)
        alpha = np.maximum(np.clip(field[..., 0] * 64 / 255 - 32 + 0.5, 0, 1), line)
        return colour, alpha * visible

    entry = meta[name]
    (ox, oy), (w, h) = entry["origin"], entry["size"]
    atlas = load(f"ink/{name}.png")

    def cell(column, row, x, y):
        return sample(atlas, np.clip(x - ox, 0, w - 1) + column * w, np.clip(y - oy, 0, h - 1) + row * h)

    value = lambda v: np.maximum(v - 32, 0) / 223  # alpha_safe()
    shapes = [(3, 0), (4, 0), (0, 1)]
    shape = cell(*shapes[step], from_x, from_y) * (1 - t) + cell(*shapes[step + 1], to_x, to_y) * t
    paint = cell(step, 0, from_x, from_y) * (1 - t) + cell(step + 1, 0, to_x, to_y) * t
    colour = paint[..., :3]
    for tone, rgb in ((shape[..., 0] * 256 / 255 - 128, (138, 152, 224)),
                      (value(shape[..., 3]) * 256 - 128, (138, 152, 224))):
        colour = over(colour, np.float32(rgb), np.clip(tone + 0.5, 0, 1))
    a = cell(1 + 2 * step, 1, from_x, from_y)
    b = cell(2 + 2 * step, 1, to_x, to_y)
    line = stroke((a[..., 1] * (1 - t) + b[..., 1] * t) * 16 / 255,
                  (a[..., 2] * (1 - t) + b[..., 2] * t) * 32 / 255)
    line = np.maximum(line, stroke(value(a[..., 3]) * 16 * (1 - t), a[..., 0] * 32 / 255))
    line = np.maximum(line, stroke(value(b[..., 3]) * 16 * t, b[..., 0] * 32 / 255))
    ink = np.float32(entry["color"][::-1]) * 255 * (value(paint[..., 3]) * 2)[..., None]
    colour = colour + (ink - colour) * line[..., None]
    ramp = np.maximum(shape[..., 1] * 24 / 255, 1)
    alpha = np.maximum(np.clip((shape[..., 2] * 64 / 255 - 32) / ramp + 0.5, 0, 1), line)
    inside = (from_x >= ox) & (from_x < ox + w) & (from_y >= oy) & (from_y < oy + h)
    if not inside.all():  # outside the atlas (calves and feet): the plain crossfade
        x = sample(load(path % (step + 1)), from_x, from_y)
        y = sample(load(path % (step + 2)), to_x, to_y)
        plain = x[..., 3] * (1 - t) + y[..., 3] * t
        mixed = (x[..., :3] * x[..., 3:] * (1 - t) + y[..., :3] * y[..., 3:] * t) \
            / np.maximum(plain, 1e-5)[..., None]
        colour = np.where(inside[..., None], colour, mixed)
        alpha = np.where(inside, alpha, plain / 255)
    return colour, alpha * visible


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("out")
    parser.add_argument("--bikini", action="store_true")
    parser.add_argument("--weights", default="1,1.5,2,2.5,3")
    parser.add_argument("--only", help="comma-separated layer names")
    args = parser.parse_args()
    layout = json.loads((art.ART / "layout.json").read_text(encoding="utf-8"))
    manifest = json.loads((art.ART / "manifest.json").read_text(encoding="utf-8"))
    meta = json.loads((art.ART / "ink" / "meta.json").read_text(encoding="utf-8"))
    names = args.only.split(",") if args.only else [n for n in LAYERS if args.bikini or n != "bikinitop_chest"]
    frames = []
    for weight in (float(w) for w in args.weights.split(",")):
        canvas = np.full((VIEW[3], VIEW[2], 3), BACKGROUND, np.float32)
        for name in names:
            canvas = over(canvas, *layer(name, weight - 1.0, layout, manifest, meta))
        frame = canvas.clip(0, 255).astype(np.uint8)
        cv2.putText(frame, f"{weight:g}", (20, 50), cv2.FONT_HERSHEY_SIMPLEX, 1.5, (0, 0, 0), 3)
        frames.append(frame)
    cv2.imwrite(args.out, np.hstack(frames))


if __name__ == "__main__":
    main()
