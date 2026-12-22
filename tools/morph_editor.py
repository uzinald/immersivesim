#!/usr/bin/env python3
"""Visual morph editor. Run `python tools/morph_editor.py`; see docs/morph_editor.md.

    python tools/morph_editor.py             open the editor in the browser
    python tools/morph_editor.py build       rebuild every saved project
"""
import json
import re
import shutil
import subprocess
import sys
import webbrowser
from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path
from urllib.parse import parse_qs, urlparse

import cv2
import numpy as np
from scipy.interpolate import RBFInterpolator

import rebuild_art as helper

ROOT = helper.ROOT
PROJECTS = ROOT / "art/morph_projects"
PORT = 8765
# Body parts a garment can follow. Add new body parts here.
PARTS = ["chest", "belly", "torso", "hips", "leg_left", "leg_right", "arm_left", "arm_right"]


def stage_count():
    text = (ROOT / "scripts/rig/rig_params.gd").read_text(encoding="utf-8")
    return len(re.search(r"STAGE_WEIGHTS_LBS := \[(.*?)\]", text)[1].split(","))


def safe(name):
    if not re.fullmatch(r"[a-z0-9_]+", name or ""):
        sys.exit("Ids may only use a-z, 0-9 and _")
    return name


def project_path(item, piece):
    return PROJECTS / f"{safe(item)}__{safe(piece)}.json"


def describe(item, piece):
    """The saved project, or a fresh one filled in from clothing.json."""
    path = project_path(item, piece)
    project = json.loads(path.read_text()) if path.exists() else {"points": []}
    entry = helper.clothing().get(item, {})
    old = next((p for p in entry.get("pieces", []) if p["id"] == piece), {})
    art = [old[k] for k in helper.stage_keys(old)] if old else []
    art += [f"res://art/clothing/{item}/{piece}_w{k}.png" for k in range(len(art) + 1, stage_count() + 1)]
    project.update(item=item, piece=piece, art=art, exists=bool(old),
                   ink=old.get("ink") or f"{item}_{piece}")
    project.setdefault("label", entry.get("label", item.replace("_", " ").capitalize()))
    project.setdefault("covers", old.get("weights", {}).get("from", "chest"))
    project.setdefault("hide", bool(entry.get("hide_parts")))
    project.setdefault("threshold", 110)
    project["missing"] = [a for a in art if not helper.local(a).is_file()]
    return project


def field(points, a, b, rect, smooth=0.0):
    """Shift from shape `a` to shape `b` (arrays of x,y) for every pixel of rect, in a-space."""
    step = 4
    xs = rect["x"] + np.arange(0, rect["w"] + step, step)
    ys = rect["y"] + np.arange(0, rect["h"] + step, step)
    grid = np.stack(np.meshgrid(xs, ys), -1).astype(float)
    src, shift = points[:, a], points[:, b] - points[:, a]
    if len(src) >= 3 and np.linalg.matrix_rank(src - src.mean(0)) == 2:
        src, keep = np.unique(src, axis=0, return_index=True)
        out = RBFInterpolator(src, shift[keep], smoothing=smooth)(grid.reshape(-1, 2)).reshape(grid.shape)
    else:
        out = np.broadcast_to(shift.mean(0) if len(shift) else (0.0, 0.0), grid.shape)
    out = out.astype(np.float32)
    full = cv2.resize(out, None, fx=step, fy=step, interpolation=cv2.INTER_LINEAR)
    return np.ascontiguousarray(full[:rect["h"], :rect["w"]])


def preview(item, piece, points, position):
    """Quarter-size in-between picture: both drawings warped to the blended points, crossfaded."""
    art = describe(item, piece)["art"]
    k = min(int(position), len(art) - 2)
    t = position - k
    p = np.array(points, float).reshape(-1, len(art), 2) / 4
    blend = p[:, k] * (1 - t) + p[:, k + 1] * t
    pairs = np.stack([blend, p[:, k], p[:, k + 1]], 1)
    rect = {"x": 0, "y": 0, "w": 650, "h": 900}
    gx, gy = np.meshgrid(np.arange(650, dtype=np.float32), np.arange(900, dtype=np.float32))
    out = 0
    for index, weight in ((1, 1 - t), (2, t)):
        image = cv2.imread(str(helper.local(art[k + index - 1])), cv2.IMREAD_UNCHANGED)
        image = cv2.resize(image, (650, 900), interpolation=cv2.INTER_AREA).astype(np.float32)
        image[..., :3] *= image[..., 3:] / 255  # premultiply so edges blend cleanly
        shift = field(pairs, 0, index, rect)
        out += weight * cv2.remap(image, gx + shift[..., 0], gy + shift[..., 1], cv2.INTER_LINEAR)
    out[..., :3] *= 255 / np.maximum(out[..., 3:], 1)
    return cv2.imencode(".png", out.clip(0, 255).astype(np.uint8))[1].tobytes()


def register(ink_name=None):
    """Teach make_ink_morphs about saved projects (all of them, or one by ink name)."""
    import make_ink_morphs as ink

    saved = [json.loads(f.read_text()) for f in sorted(PROJECTS.glob("*.json"))]
    saved = {s["ink"]: s for s in saved if ink_name in (None, s["ink"])}
    for name, s in saved.items():
        folder = helper.local(s["art"][0]).parent.relative_to(ROOT / "art").as_posix()
        stem = re.sub(r"_w1\.png$", "", Path(s["art"][0]).name)
        ink.PARTS[name] = {"path": f"{folder}/{stem}_w%d.png", "ink": s["threshold"]}
    original_1, original_2 = ink.initial_step_1, ink.initial_step_2

    def first(name, drawings, rect):
        if name not in saved:
            return original_1(name, drawings, rect)
        return field(np.array(saved[name]["points"], float), 0, 1, rect)

    def second(name, spec, drawings, big):
        if name not in saved:
            return original_2(name, spec, drawings, big)
        return field(np.array(saved[name]["points"], float), 1, 2, big)

    ink.initial_step_1, ink.initial_step_2 = first, second
    return ink, saved


def write_item(s):
    """Add or update the piece in clothing.json, keeping settings already there."""
    file = ROOT / "art/clothing.json"
    data = json.loads(file.read_text(encoding="utf-8"))
    entry = data["items"].get(s["item"])
    if entry is None:
        slot = {"leg_left": "thighs", "leg_right": "thighs", "arm_left": "arms", "arm_right": "arms"}
        entry = data["items"][s["item"]] = {"label": s["label"], "pieces": [],
                                            "slots": [slot.get(s["covers"], s["covers"])]}
        if s["hide"]:
            entry["hide_parts"] = [s["covers"]]
    piece = next((p for p in entry["pieces"] if p["id"] == s["piece"]), None)
    if piece is None:
        piece = {"kind": "overlay", "id": s["piece"], "layer": {"above": s["covers"]},
                 "weights": {"from": s["covers"]}, "follow": [{"part": s["covers"], "strength": 1.0}]}
        entry["pieces"].append(piece)
    for k, path in enumerate(s["art"]):
        piece["texture" if k == 0 else "next_texture" if k == 1 else f"next_texture_{k}"] = path
    for k in range(1, len(s["art"])):
        suffix = "" if k == 1 else f"_{k}"
        piece["landmark_map" + suffix] = f"res://art/morph_maps/{s['ink']}{suffix}.png"
    piece["ink"] = s["ink"]
    file.write_bytes((json.dumps(data, indent=2) + "\n").encode("utf-8"))


def build(only=None):
    ink, saved = register(only)
    layout = json.loads((ROOT / "art/layout.json").read_text(encoding="utf-8"))
    meta_path = ink.INK_OUT / "meta.json"
    for name, s in saved.items():
        if len(s["art"]) != 3:
            sys.exit("make_ink_morphs.build() handles 3 stages. See 'More stages' in docs/morph_editor.md.")
        if len(s["points"]) < 3:
            sys.exit(f"{name}: place at least 3 points (not in one straight line).")
        for f in (ROOT / "art/morph_maps").glob(f"{name}*.png"):  # keep the first original
            backup = PROJECTS / "backup" / f.name
            backup.parent.mkdir(parents=True, exist_ok=True)
            if not backup.exists():
                shutil.copy(f, backup)
        meta = json.loads(meta_path.read_text())
        ink.build(name, ink.PARTS[name], layout, meta)
        meta_path.write_text(json.dumps(meta, indent=2) + "\n")
        write_item(s)


def run_build(item, piece):
    """Build in a fresh process (so patches don't pile up), then validate and import."""
    name = describe(item, piece)["ink"]
    run = subprocess.run([sys.executable, __file__, "build", name], cwd=ROOT, capture_output=True, text=True)
    log = run.stdout + run.stderr
    if run.returncode == 0:
        log += subprocess.run([sys.executable, str(ROOT / "tools/validate_clothing.py")],
                              capture_output=True, text=True).stdout
        if godot := helper.find_godot(None):
            done = subprocess.run([godot, "--headless", "--path", str(ROOT), "--import"], capture_output=True)
            log += "Imported. Press Play.\n" if done.returncode == 0 else "Godot import failed.\n"
        else:
            log += "Click into the Godot editor to import, then press Play.\n"
    return log


class Handler(BaseHTTPRequestHandler):
    def send(self, body, kind="application/json", code=200):
        if kind == "application/json":
            body = json.dumps(body).encode()
        self.send_response(code)
        self.send_header("Content-Type", kind)
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        self.wfile.write(body)

    def handle_request(self, data):
        url = urlparse(self.path)
        q = {k: v[0] for k, v in parse_qs(url.query).items()}
        if self.headers.get("Host") not in (f"127.0.0.1:{PORT}", f"localhost:{PORT}"):
            return self.send({"error": "local use only"}, code=403)
        try:
            if url.path == "/":
                return self.send((ROOT / "tools/morph_editor.html").read_bytes(), "text/html; charset=utf-8")
            if url.path == "/info":
                items = {i: [p["id"] for p in it["pieces"]] for i, it in helper.clothing().items()}
                return self.send({"items": items, "parts": PARTS})
            if url.path == "/project":
                return self.send(describe(q["item"], q["piece"]))
            if url.path == "/image":
                path = helper.local(q["path"]).resolve()
                if ROOT / "art" not in path.parents or path.suffix != ".png":
                    raise ValueError("not an art file")
                return self.send(path.read_bytes(), "image/png")
            if url.path == "/preview":
                return self.send(preview(data["item"], data["piece"], data["points"], data["position"]), "image/png")
            if url.path == "/save":
                PROJECTS.mkdir(exist_ok=True)
                project_path(data["item"], data["piece"]).write_text(json.dumps(data, indent=1))
                return self.send({"log": "Saved."})
            if url.path == "/build":
                return self.send({"log": run_build(data["item"], data["piece"])})
            self.send({"error": "not found"}, code=404)
        except (Exception, SystemExit) as error:
            self.send({"error": str(error)}, code=400)

    def do_GET(self):
        self.handle_request(None)

    def do_POST(self):
        if self.headers.get("Content-Type") != "application/json":  # blocks other websites
            return self.send({"error": "json only"}, code=403)
        self.handle_request(json.loads(self.rfile.read(int(self.headers["Content-Length"]))))

    def log_message(self, *args):
        pass


if __name__ == "__main__":
    if sys.argv[1:2] == ["build"]:
        build(sys.argv[2] if len(sys.argv) > 2 else None)
    else:
        server = HTTPServer(("127.0.0.1", PORT), Handler)
        print(f"Morph editor: http://127.0.0.1:{PORT}  (Ctrl+C to stop)")
        webbrowser.open(f"http://127.0.0.1:{PORT}")
        server.serve_forever()
