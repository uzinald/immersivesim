#!/usr/bin/env python3
"""Art helper. Full instructions: docs/rebuild_art.md

    python tools/rebuild_art.py                          add new / repainted clothing variants
    python tools/rebuild_art.py template bikinitop bikinitop_red    copy art to paint over
    python tools/rebuild_art.py rebuild                  after recolouring the ORIGINAL art
    python tools/rebuild_art.py rebuild --check          only show the detected shading colour
    python tools/rebuild_art.py rebuild --shadow E0988A  give the shading colour(s) yourself
"""
import argparse
import copy
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

try:
    import cv2
    import numpy as np
    from PIL import Image
    import scipy, skimage  # noqa: F401  (used by the build scripts)
except ImportError as error:
    sys.exit(f"Missing Python package ({error.name}). Run:\n"
             "  python -m pip install numpy opencv-python-headless scipy scikit-image pillow")

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "tools"))
STATE = ROOT / "art/ink/variants_state.json"
SCRIPTS = ["generate_art_landmarks", "make_chest_maps", "make_line_morphs",
           "make_stage3_maps", "make_ink_morphs"]  # order matters


def detect():
    """Flat chest colours besides the base skin that cover over 3% of every stage."""
    stages = []
    for path in sorted((ROOT / "art/parts/chest").glob("chest_base_w*.png")):
        a = np.array(Image.open(path).convert("RGBA")).astype(int)
        px = a[a[..., 3] > 250][:, :3]
        colours, counts = np.unique(px, axis=0, return_counts=True)
        picked = []
        for i in counts.argsort()[::-1]:
            c = colours[i]
            if c.max() < 120 or any(np.abs(c - p).max() <= 14 for p in picked):
                continue  # line art, or a near-copy of a colour already picked
            if (np.abs(px - c).max(1) <= 7).mean() < 0.03:
                continue
            picked.append(c)
        stages.append(picked)
    if not stages[0]:
        sys.exit("No flat colours found in the chest art. Use --shadow.")
    shared = [c for c in stages[0][1:]  # [0] is the base skin
              if all(any(np.abs(c - d).max() <= 7 for d in other) for other in stages[1:])]
    shared = sorted(shared[:2], key=lambda c: -int(c.sum()))  # lighter first
    return [tuple(int(v) for v in c) for c in shared]


def patch(path, pattern, replacement, count):
    file = ROOT / path
    text, found = re.subn(pattern, replacement, file.read_text(encoding="utf-8"), flags=re.M)
    if found != count:
        sys.exit(f"{path}: expected {count} match(es), found {found}. Has the file changed?")
    file.write_bytes(text.encode("utf-8"))  # keeps LF endings


def apply(tones):
    light, dark = tones[0], tones[-1]
    bgr = lambda c: f"({c[2]}, {c[1]}, {c[0]})"
    bands = f"[[{bgr(light)}]]" if light == dark else f"[[{bgr(light)}, {bgr(dark)}], [{bgr(dark)}]]"
    patch("tools/make_ink_morphs.py", r"^BANDS = .*$", f"BANDS = {bands}  # B, G, R", 1)
    for name, c in (("LIGHT", light), ("DARK", dark)):
        vec = ", ".join(f"{v / 255:.3f}" for v in c)
        patch("shaders/ink_morph.gdshaderinc", rf"^const vec3 INK_TONE_{name} = .*$",
              f"const vec3 INK_TONE_{name} = vec3({vec});", 1)
    patch("tools/preview_morphs.py",
          r"\(shape\[\.\.\., 0\] \* 256 / 255 - 128, \([\d, ]+\)\),(\s+)\(value\(shape\[\.\.\., 3\]\) \* 256 - 128, \([\d, ]+\)\)",
          lambda m: f"(shape[..., 0] * 256 / 255 - 128, {bgr(light)}),{m[1]}(value(shape[..., 3]) * 256 - 128, {bgr(dark)})", 1)


def clothing():
    return json.loads((ROOT / "art/clothing.json").read_text(encoding="utf-8"))["items"]


def local(res):
    return ROOT / res.removeprefix("res://")


def stage_keys(piece):
    """texture, next_texture, next_texture_2, next_texture_3 ... in weight order."""
    found = [k for k in piece if re.fullmatch(r"texture|next_texture(_\d+)?", k)]
    return sorted(found, key=lambda k: 0 if k == "texture" else int(k[13:] or 1))


def textures(item):
    return [local(p[k]) for p in item["pieces"] for k in stage_keys(p)]


def originals():
    """Items that can be recoloured: hand-made, overlay-only."""
    return {i: it for i, it in clothing().items()
            if "variant_of" not in it and it["pieces"] and all(p["kind"] == "overlay" for p in it["pieces"])}


def alpha(path):
    return np.array(Image.open(path).convert("RGBA"))[..., 3] > 128


def outline_difference(folder, item):
    worst = 0.0
    for path in textures(item):
        base, new = alpha(path), alpha(folder / path.name)
        if base.shape != new.shape:
            return 1.0
        worst = max(worst, (base != new).sum() / max(base.sum(), 1))
    return worst


def find_source(folder):
    """Which item is this folder a repaint of? Matched by file names and outline."""
    matches, problems = [], []
    for item_id, item in originals().items():
        names = [p.name for p in textures(item)]
        present = [n for n in names if (folder / n).is_file()]
        if not present:
            continue
        if len(present) < len(names):
            problems.append(f"like {item_id}, but missing: {', '.join(n for n in names if n not in present)}")
            continue
        off = outline_difference(folder, item)
        if off <= 0.005:
            matches.append((off, not folder.name.startswith(item_id), item_id))
        else:
            problems.append(f"outline differs from {item_id} by {off:.1%} (must match; is the canvas 2600x3600?)")
    if not matches:
        sys.exit("; ".join(problems) or "no file names match any clothing item")
    return min(matches)[2]


def bake(source_ink, ink_name, base_paths, new_paths):
    """Run make_ink_morphs.build() with the new paint and the original's lines and shapes.

    Reusing build() means extra weight stages added there apply to variants too.
    """
    import make_ink_morphs as ink

    if source_ink not in ink.PARTS:  # made with the morph editor
        import morph_editor
        morph_editor.register(source_ink)
    spec = ink.PARTS[source_ink]
    paint = {p.resolve(): n for p, n in zip(base_paths, new_paths)}
    used, plain = set(), {}
    saved = {k: getattr(ink, k) for k in dir(ink) if k == "Drawing" or k.startswith("initial_step_")}
    saved_out, saved_write, saved_chain = ink.INK_OUT, ink.art.write_map, ink.chain_maps.chain

    def drawing(path, threshold):
        base = saved["Drawing"](path, threshold)
        key = Path(path).resolve()
        if key not in paint:
            sys.exit(f"make_ink_morphs reads {path.name}, which clothing.json doesn't list for this item.")
        used.add(key)
        new = copy.copy(base)  # original line positions, so dark patterns are not mistaken for lines
        new.image = ink.art.read_image(paint[key])
        new.lum = new.image[..., :3].astype(np.float32) @ np.float32([0.0722, 0.7152, 0.2126])
        plain[id(new)] = base
        return new

    def unpainted(function):  # starting shape maps must come from the original art
        def call(*args):
            swap = lambda a: [plain.get(id(d), d) for d in a] if isinstance(a, list) else a
            return function(*map(swap, args))
        return call

    meta = {}
    with tempfile.TemporaryDirectory() as tmp:
        try:
            ink.Drawing = drawing
            for name, function in saved.items():
                if name != "Drawing":
                    setattr(ink, name, unpainted(function))
            ink.INK_OUT = Path(tmp)
            ink.art.write_map = ink.chain_maps.chain = lambda *a, **k: None  # never touch the shape maps
            layout = json.loads((ROOT / "art/layout.json").read_text(encoding="utf-8"))
            ink.build(source_ink, spec, layout, meta)
            if len(used) != len(paint):
                sys.exit(f"The item has {len(paint)} stages but make_ink_morphs only bakes {len(used)}. "
                         "Add the new stage there (and in the game) first.")
            shutil.copy(Path(tmp) / f"{source_ink}.png", saved_out / f"{ink_name}.png")
        finally:
            for name, function in saved.items():
                setattr(ink, name, function)
            ink.INK_OUT, ink.art.write_map, ink.chain_maps.chain = saved_out, saved_write, saved_chain
    meta_path = saved_out / "meta.json"
    everything = json.loads(meta_path.read_text())
    everything[ink_name] = meta[source_ink]
    meta_path.write_text(json.dumps(everything, indent=2) + "\n")


def fingerprint(item):
    """Changes when the paint, the original art, its maps or the baker change."""
    source = clothing()[item["variant_of"]]
    files = textures(item) + textures(source) + [ROOT / "tools/make_ink_morphs.py"]
    files += [local(v) for p in source["pieces"] for k, v in p.items() if k.startswith("landmark_map")]
    digest = hashlib.sha256()
    for f in files:
        digest.update(f.read_bytes())
    return digest.hexdigest()


def preview(source_ink, ink_name, stages, out):
    import preview_morphs as pm

    if source_ink not in pm.LAYERS:
        return
    original = pm.load
    read = lambda f: json.loads((ROOT / "art" / f).read_text(encoding="utf-8"))
    layout, manifest, meta = read("layout.json"), read("manifest.json"), read("ink/meta.json")
    meta[source_ink] = meta[ink_name]
    pm.load = lambda p: original(f"ink/{ink_name}.png" if p == f"ink/{source_ink}.png" else p)
    frames = []
    try:
        for weight in np.arange(1, stages + 0.1, 0.5):
            canvas = np.full((pm.VIEW[3], pm.VIEW[2], 3), pm.BACKGROUND, np.float32)
            for name in pm.LAYERS:
                if name != "bikinitop_chest" or source_ink == name:
                    canvas = pm.over(canvas, *pm.layer(name, weight - 1.0, layout, manifest, meta))
            frames.append(canvas.clip(0, 255).astype(np.uint8))
        cv2.imwrite(str(out), np.hstack(frames))
        print("  preview:", out)
    except Exception as error:  # a preview problem must not block the item
        print(f"  (no preview: {error})")
    finally:
        pm.load = original


def make_variant(new_id, item):
    source = clothing()[item["variant_of"]]
    for piece in item["pieces"]:
        if "ink" not in piece:
            continue
        base = next(p for p in source["pieces"] if p["id"] == piece["id"])
        keys = stage_keys(base)
        print(f"  baking {piece['ink']} ({len(keys)} stages) ...", flush=True)
        bake(base["ink"], piece["ink"], [local(base[k]) for k in keys], [local(piece[k]) for k in keys])
        preview(base["ink"], piece["ink"], len(keys), ROOT.parent / f"preview_{new_id}.png")


def new_item(folder):
    new_id = folder.name
    if not re.fullmatch(r"[a-z0-9_]+", new_id) or new_id in clothing():
        sys.exit("folder name must be a new id using only a-z, 0-9 and _")
    source = find_source(folder)
    if all(np.array_equal(np.array(Image.open(p)), np.array(Image.open(folder / p.name)))
           for p in textures(originals()[source])):
        sys.exit("not painted yet (the drawings are still identical to the original)")
    item = copy.deepcopy(originals()[source])
    item.pop("default_equipped", None)
    colour = new_id.removeprefix(source).strip("_").replace("_", " ")
    item["label"] = (f"{colour} {item['label'].lower()}" if new_id.startswith(source)
                     else new_id.replace("_", " ")).capitalize()
    item["variant_of"] = source
    staged = [p for p in item["pieces"] if "ink" in p]
    for piece in item["pieces"]:
        for key in stage_keys(piece):
            piece[key] = f"res://art/clothing/{new_id}/{Path(piece[key]).name}"
    for piece in staged:
        piece["ink"] = new_id if len(staged) == 1 else f"{new_id}_{piece['id']}"
    print(f"  matches '{source}'")
    make_variant(new_id, item)  # before clothing.json, so a failure leaves it untouched
    text = json.dumps({new_id: item}, indent=2)[1:-2].replace("\n", "\n  ")
    patch("art/clothing.json", r"\n  \}\n\}\s*\Z", lambda m: "," + text + m[0], 1)


def find_godot(given):
    for name in (given, os.environ.get("GODOT"), "godot", "godot4"):
        if name and (found := shutil.which(name)):
            return found
    return None


def sync(godot, force=False):
    """Add new variant folders and rebake changed ones."""
    state = json.loads(STATE.read_text()) if STATE.exists() else {}
    items = clothing()
    used = {p.parent.name for item in items.values() for p in textures(item)}
    folders = sorted(d for d in (ROOT / "art/clothing").iterdir() if d.is_dir() and d.name not in used)
    jobs = [(d.name, lambda d=d: new_item(d)) for d in folders]
    done, failed = [], []
    for i, it in items.items():
        if "variant_of" not in it:
            continue
        if missing := [p.name for p in textures(it) if not p.is_file()]:
            print(f"\n{i}:\n  SKIPPED: drawings missing ({', '.join(missing)}). Restore them or delete the entry.")
            failed.append(i)
        elif force or state.get(i) != fingerprint(it):
            jobs.append((i, lambda i=i, it=it: make_variant(i, it)))
    for name, job in jobs:
        print(f"\n{name}:", flush=True)
        try:
            job()
            state[name] = fingerprint(clothing()[name])
            STATE.write_text(json.dumps(state, indent=2) + "\n")
            done.append(name)
        except (SystemExit, Exception) as error:
            print("  SKIPPED:", error)
            failed.append(name)
    if not jobs and not failed:
        print("Nothing new or repainted.")
    subprocess.run([sys.executable, str(ROOT / "tools/validate_clothing.py")])
    if done or force:
        if engine := find_godot(godot):
            print("Importing into Godot ...", flush=True)
            subprocess.run([engine, "--headless", "--path", str(ROOT), "--import"], check=True,
                           capture_output=True)
            print("Imported. Press Play.")
        else:
            print("Click into the Godot editor, wait for the import bar to finish, then press Play.")
    if done:
        print("Ready:", ", ".join(done))
    if failed:
        sys.exit("Not added: " + ", ".join(failed))


def template(source, new_id):
    if source not in originals():
        sys.exit(f"Can recolour: {', '.join(originals())}")
    if not re.fullmatch(r"[a-z0-9_]+", new_id) or new_id in clothing():
        sys.exit("Pick a new id using a-z, 0-9 and _")
    folder = ROOT / "art/clothing" / new_id
    folder.mkdir(exist_ok=True)
    for path in textures(originals()[source]):
        if not (folder / path.name).exists():
            shutil.copy(path, folder / path.name)
        print(folder.relative_to(ROOT) / path.name)


def rebuild(args):
    if args.shadow:
        tones = sorted((tuple(bytes.fromhex(h.lstrip("#"))) for h in args.shadow[:2]), key=lambda c: -sum(c))
    else:
        tones = detect()
    if not tones:
        sys.exit("No shading colour found on all stages. Use --shadow.")
    print("Chest shading (RGB):", ", ".join("#%02X%02X%02X" % c for c in tones))
    if args.check:
        return
    apply(tones)
    weak = []
    for script in SCRIPTS:
        print(f"\n== {script}", flush=True)
        run = subprocess.run([sys.executable, str(ROOT / "tools" / f"{script}.py")],
                             cwd=ROOT, capture_output=True, text=True)
        print(run.stdout, end="")
        if run.returncode:
            sys.exit(run.stderr + f"\n{script} failed; stopping.")
        weak += [l for l in run.stdout.splitlines()
                 if (m := re.search(r"(\d+)% of lines paired", l)) and int(m[1]) < 90]
    for name, extra in (("preview.png", []), ("preview_bikini.png", ["--bikini"])):
        subprocess.run([sys.executable, str(ROOT / "tools/preview_morphs.py"), str(ROOT.parent / name), *extra],
                       cwd=ROOT, check=True)
    # Re-apply morph editor projects, which the pipeline above may have overwritten.
    subprocess.run([sys.executable, str(ROOT / "tools/morph_editor.py"), "build"], cwd=ROOT, check=True)
    sync(args.godot, force=True)
    if weak:
        print("Check these, lines did not pair well:", *weak, sep="\n  ")


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("command", nargs="?", choices=["template", "rebuild"])
    parser.add_argument("item", nargs="?")
    parser.add_argument("new_id", nargs="?")
    parser.add_argument("--godot", help="path to the Godot console executable")
    parser.add_argument("--check", action="store_true")
    parser.add_argument("--shadow", nargs="+", metavar="RRGGBB")
    args = parser.parse_args()
    if args.command == "template":
        if not args.new_id:
            parser.error("template needs <item> <new_id>")
        template(args.item, args.new_id)
    elif args.command == "rebuild":
        rebuild(args)
    elif args.check or args.shadow:
        parser.error("--check and --shadow go with 'rebuild'")
    else:
        sync(args.godot)


if __name__ == "__main__":
    main()
