# rebuild_art.py instructions

Run every command from the project root (the folder with `project.godot`).

## One-time setup

1. Install Python 3.10 or newer.
2. `python -m pip install numpy opencv-python-headless scipy scikit-image pillow`
3. Put `rebuild_art.py` in `tools/` (and this file in `docs/` if you like).
4. Optional, so the script imports into Godot itself: set the `GODOT` environment variable to the Godot console executable, or add `--godot "C:\path\to\Godot_console.exe"`.

## Add a recolored or retextured clothing item

1. Make a folder `art/clothing/<new_id>/` using `a-z`, `0-9` and `_`, for example `bikinitop_red`.
2. Save your drawings there with the **same file names as the original**: `chest_w1.png`, `chest_w2.png`, `chest_w3.png` for the bikini top, or `hips_w1.png` and so on for the shorts.
   To start from copies: `python tools/rebuild_art.py template bikinitop bikinitop_red`
3. Run `python tools/rebuild_art.py`
4. If the script didn't import for you, click into the Godot editor and wait for the import bar.
5. Press Play and pick the item in the equipment inventory. It isn't worn by default.

A folder named `<original>_<color>` gets a label like "Red bikini top". To change it, edit `label` in `art/clothing.json`.

### Drawing rules

- Full 2600x3600 transparent RGBA PNG.
- Keep the outline and lines where they are. Change only color, shading and pattern. An outline that differs by more than 0.5% is rejected.
- Lines follow the original's positions, so new or moved interior lines won't morph properly.
- Patterns crossfade between stages. Put stripes and dots in matching places on every stage, or they look doubled in between.

## Repaint a variant

Save over the PNGs and run `python tools/rebuild_art.py` again. Only changed variants are rebuilt.

## Recolor the original body or clothing art

1. Overwrite the art in `art/parts/` or `art/clothing/<original>/`.
2. Run `python tools/rebuild_art.py rebuild`. It takes several minutes and also rebuilds all variants.

- `rebuild --check` shows the detected chest shading color without changing anything.
- `rebuild --shadow E0988A` sets it by hand. Give two colors for light and dark shading.

## Check the result

`preview_<new_id>.png` is written one folder above the project (bikini and shorts items). It is an approximation, so also move the weight slider in the game.

## Messages

| Message | What to do |
|---|---|
| Missing Python package | Run the pip command above |
| not painted yet | Paint the copied drawings, then run again |
| missing: chest_w2.png | Add every stage under the exact file name |
| outline differs from ... | Paint over a template copy without changing transparency |
| no file names match any clothing item | Compare the file names with the original's folder |
| drawings missing | A variant's PNGs were moved or deleted. Restore them or remove its entry |

## Remove a variant

Delete its folder, its entry in `art/clothing.json`, `art/ink/<id>.png` and `.png.import`, and its entries in `art/ink/meta.json` and `art/ink/variants_state.json`. Watch the commas in the JSON.

## More weight stages

Variants take their stage list from the original item and are baked by your own `make_ink_morphs.build()`. The game and build scripts currently support **three** stages.

A fourth needs work in the rig, shaders, `ClothingManager` and build scripts first (see `art_morph_handoff.md`). After that, add `next_texture_3` and `landmark_map_3` to the original item and draw a `_w4.png` for each variant. The variant code should need no change, as long as `build()` still creates drawings with `Drawing(...)` and starting maps with `initial_step_*`. The preview script would need updating too.

## Not covered

Clothing with new shapes or lines, and alternate body skins.
