# Morph editor

Make weight-morphing clothing from your own drawings, or redo the maps of an existing item.
**Agents: read this before changing the editor, and update it in the same change.**

## Use

1. Draw each stage on the full 2600x3600 transparent canvas:
   `art/clothing/<item>/<piece>_w1.png`, `_w2.png`, `_w3.png` (e.g. `art/clothing/crop_top/chest_w1.png`).
2. From the project root run `python tools/morph_editor.py`. A browser page opens (keep the console open).
3. Type the item and piece ids, then **Open**. Set **Covers** (the body part it follows). Tick
   **hides that body part** only if your drawing includes the body, like the bikini top.
4. Click to add a point. It appears on every stage. Drag it on each stage onto the same spot of the
   drawing. **Stages** switches between 1 to 2 and 2 to 3; wheel zooms, right-drag pans.
5. Drag **Preview** across. Doubled or bent lines mean add or move a point there.
6. **Build**, read the log, then press Play and equip the item.

Point placement: start with ends and corners (strap ends, hem corners, tips), then points every
60 to 100 px along outlines, then interior lines. The log's "% of lines paired" should be 95 or more;
under 90 needs more or better points (a line missing from one stage also lowers it).
On a test copy of the bikini, 23 points gave 99% / 88% and 46 points gave 100% / 97%.

**Line darkness**: pixels darker than this count as lines (110 usual; 40 for dark fabric such as denim;
135 for light purple lines).

One project is one piece. For several pieces, repeat with the same item id and new piece ids.
The first build sets slot, layer, weights and follow from **Covers**; fine-tune them in
`art/clothing.json` (see `clothing.md`). Later builds keep your edits, so changing Label, Covers or
hides in the editor afterwards has no effect; edit `clothing.json` instead.

## Redoing an existing item

Open e.g. `jeanshorts` / `hips`, place points, Build. This **replaces the current maps**; the first
originals are copied to `art/morph_projects/backup/`. Saved projects are re-applied by
`rebuild_art.py rebuild`. Running `make_ink_morphs.py` directly overwrites them; run
`python tools/morph_editor.py build` afterwards.

## Limits

- Overlay clothing only. No `replace` pieces (pants swapping the legs) and no body part art.
- The editor's points and preview take any number of stages, but **Build needs exactly 3**.
- The preview is a crossfade of warped drawings, without line snapping. Judge the result in game.

## Files

| File | Role |
|---|---|
| `tools/morph_editor.py` | Local server, preview, build |
| `tools/morph_editor.html` | The page (plain JS, no build step) |
| `art/morph_projects/<item>__<piece>.json` | Saved points and settings. Commit these |

Project JSON: `item, piece, ink, label, covers, hide, threshold, art[]` (one `res://` path per stage) and
`points[]`, each point a list of `[x, y]` canvas pixels, one per stage.

## How build works

`register()` adds the project to `make_ink_morphs.PARTS` and replaces `initial_step_1/2` with a
thin-plate spline through the points (`field()`). `ink.build()` then snaps to lines and writes
`art/morph_maps/<ink>[_2].png`, `art/ink/<ink>.png` and `meta.json`. `write_item()` updates `clothing.json`.
`rebuild_art.py` calls `register()` so recolours of editor-made items work.

## Extending

- **New body part to cover:** add it to `PARTS` in `morph_editor.py`. It must already be a part the
  rig knows. Add a slot mapping in `write_item()` if the slot name differs.
- **New clothing type** (another slot, layer rule, weights, follow): change the defaults in `write_item()`,
  add a control in the HTML, and carry the value in `describe()` and `collect()`.
- **More stages:** first the game (rig, shaders, `ClothingManager`, atlas layout in
  `make_ink_morphs.build()`; see `art_morph_handoff.md`). Then in the editor, generalise `second()` in
  `register()` to every later step and remove the 3-stage check in `build()`. Stage count is read from
  `RigParams.STAGE_WEIGHTS_LBS`.
- **Another morph axis** (empty to full stomach): not built. The game currently treats fullness as mesh
  deformation, not drawings, so it needs (1) a game path that blends maps by `stomach_fullness`,
  including how it combines with each weight stage, (2) an `axis` field in the project, with art
  names and stage count per axis in `describe()`, (3) a build step for that axis. `field()` and
  `preview()` only see a sequence of drawings, so they can be reused.
- **Check after changes:** open a project, move the preview, Build, run
  `python tools/validate_clothing.py`, and test weights between stages in Godot.
