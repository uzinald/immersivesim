# Artwork and morph handoff

Read this before touching anything that changes with weight. The rig is skinned `Polygon2D` layers
(see [character_rig.md](character_rig.md)). The user likes focused checks and quick visual iteration,
not broad test suites. Ask before changing the intended artwork.

## The model

- Three drawn stages: `w1` 142 lbs, `w2` 180 lbs, `w3` 220 lbs (`RigParams.STAGE_WEIGHTS_LBS`).
  `stage_position()` is 0, 1, 2 at those weights; `step_progress(0)` and `(1)` are the two morphs.
- **Shape**: every mesh is in stage-1 space. Position = stage-1 point + `morph_maps/<name>.png`
  * step 1 + `<name>_2.png` * step 2. Both maps are sampled at the *stage-1* pixel. RG encode pixels
  as `(channel * 255 - 128) * 0.8`; keep them lossless, no mipmaps. Keep shifts under 94 px.
- **Picture**: lines are never crossfaded. Each drawing is split into ink-free colour, a distance
  field of its ink, a silhouette distance field and (chest) flat colour bands. The shader blends
  the *distances* and draws one edge. Only soft shading and colour crossfade.

| Part | Ink data | Shape map source | Shader |
|---|---|---|---|
| belly | `art/ink/belly_ink.png` (`make_line_morphs.py`) | traced strokes | `character_shading` belly branch |
| hips | `art/ink/hips.png` | outline anchors (`make_line_morphs.py`), then snapped to ink | `art_transition` |
| torso | `art/ink/torso.png` | row silhouettes, snapped to ink | `art_transition` |
| legs | `art/ink/leg_*.png` (above y 2700) | row silhouettes, snapped to ink | `character_shading` |
| chest | `art/ink/chest.png` | hand points, snapped to ink | `character_shading` |
| jean shorts | `art/ink/jeanshorts.png` | optical flow (1>2), hand anchors (2>3), snapped | `art_transition` overlay |
| bikini top | `art/ink/bikinitop_chest.png` | hand points, snapped to ink | `art_transition` overlay |

The half sweater has one drawing and only follows the body. Head, hair and arms have no stages.

## Rebuilding after art changes

For recolours and recoloured clothing variants, use `tools/rebuild_art.py` ([rebuild_art.md](rebuild_art.md)).
The steps below are what its `rebuild` command runs. Needs Python with `numpy opencv-python-headless scipy scikit-image pillow`. Order matters, and
`make_ink_morphs.py` must be last (it overwrites maps with their refined versions):

```
python tools/generate_art_landmarks.py   # torso, legs, shorts 1>2, waistband reveal
python tools/make_chest_maps.py          # chest, chest_follow, bikini 1>2
python tools/make_line_morphs.py         # belly and hips maps, belly ink
python tools/make_stage3_maps.py         # remaining 2>3 maps, belly_lines_3
python tools/make_ink_morphs.py          # refine maps onto ink, write art/ink (~2 min)
python tools/preview_morphs.py /tmp/p.png            # look at in-between weights
python tools/preview_morphs.py /tmp/b.png --bikini
```

Then let Godot import the PNGs. `make_ink_morphs.py chest` rebuilds only the chest; if you ran
any earlier script, rebuild every part that script writes.

**Hand-picked points tie these scripts to the current drawings.** Redrawn lines mean re-picking:
`STROKES`, `NAVEL`, `RIGHT`, `EXTRA`, `HIPS` (`make_line_morphs.py`); `CHEST_*`, `BIKINI*`,
`STRAP` (`make_stage3_maps.py`); `SHORTS` (`make_ink_morphs.py`); `CHEST`, strap and cup points
(`make_chest_maps.py`). Points are canvas pixels on the 2600x3600 art.

## Art requirements

- Full 2600x3600 canvas, aligned across stages. No separate line layer is needed.
- Ink is found by darkness: luminance under 110 (shorts 40, bikini 135; `ink` in `PARTS`) and
  thinner than 15 px. Keep shading lighter than that; a large dark patch stays in the colour.
- Draw the same lines at every stage where you can. A line missing from one stage fades to nothing
  there. The stage-2 bikini art currently lacks most of the chest outline.
- Flat hard-edged colour that travels far needs a tone entry (`BANDS`, and the matching
  `INK_TONE_*` constants in `ink_morph.gdshaderinc`), or it shows twice mid-morph. Two tones at most.
- Belly shading stays in its `_shading` file; other parts may be painted into one image.

## Adding or changing a staged part

1. Get the shape right first: a starting map from matched anchors. Match points along outlines
   (`outline_pairs`), including every tip and corner. Row-by-row silhouette maps cannot move a tip
   up or down (this once threw a spike out of the hips). Optical flow can fold over itself.
2. Add it to `PARTS` in `make_ink_morphs.py` with a case in `initial_step_1` and `initial_step_2`.
3. Read the script's report. "% of lines paired" well under 90 means the starting map is off (or a
   stage really lacks lines). The maps must not be clipped at 94 px on visible pixels.
4. Body parts: add the name to `INK_PARTS` in `character_shading.gd`. Garments: set
   `next_texture`, `landmark_map`, `next_texture_2`, `landmark_map_2` and `ink` in `clothing.json`.
5. Preview at 25, 50 and 75 % of **both** steps, bare and dressed, then check in Godot.

A fourth stage is not automatic: the maps, atlas cells, shaders, `set_second_step` paths, hit testing
and `HIP_JUNCTIONS` all assume two steps.

## Shader rules learned the hard way

- Never alpha-blend two drawings' lines, and never swap art at a threshold.
- Find the source pixel per fragment (`ink_source`, Newton). Sampling forward through a coarse
  mesh was up to 26 px off and painted outlines in the middle of the shorts. (The belly mesh is
  fine enough and samples forward.)
- Data atlases: alpha stays at 32 or above (`alpha_safe`), or Godot's alpha-border fix rewrites
  the colour channels. No VRAM compression or mipmaps. Widest atlas is about 5500 px.
- Mesh and hit testing use the maps through `character_interaction.gd`; keep them in step with the
  shaders. `preview_morphs.py` is a copy of the shader maths, so update it too.
- Art sampling uses `mesh_position` (unskinned, before touch), never skinned `VERTEX`.
- Canvas shaders do not allow `return` in `fragment()`.

## Updating existing artwork

1. Edit the full-canvas PNGs in `art/parts/<slot>/<slot>_<variant>_w<stage>.png`,
   not the cropped [pieces](../art/pieces). `w1` is the base stage; `w2` and `w3` exist
   for the chest, torso, hips, belly, belly shading, and both legs. Clothing art under
   `art/clothing/<item>` supplies overlay pieces, including the
   jean shorts, and the old hips
   variant. Keep the 2600x3600 transparent canvas and alignment. Slots and
   variants are listed in [manifest.json](../art/manifest.json).
2. The `w1` layers are rendered from the cropped pieces. After changing one,
   prepare the pieces and rebuild the generated rig as described below. The
   `w2`/`w3` art and belly shading PNGs are sampled from `art/parts`, but what you see between and
   at the stages comes from generated data: **after any staged art change, run the pipeline above.** A changed target
   must still fit the existing mesh, and related transition maps/patches may
   need adjustment.
3. Godot normally detects changed PNGs and reimports them automatically;
   wait for the import before playtesting. `.import` files store import
   settings and `.godot/imported` contains generated cache, not artwork to
   edit. Preserve custom map import settings (lossless, no mipmaps, no color
   conversion).
4. If the result is clipped or incorrectly aligned, check the piece bounds
   and mesh in [layout.json](../art/layout.json), the full-canvas alignment,
   the transition maps and the layer order; reimporting alone cannot fix
   geometry or correspondence.

### Preparing pieces safely

[prepare_pieces.py](../tools/prepare_pieces.py) requires Python and Pillow.
`python .\tools\prepare_pieces.py` **rewrites every piece and
`art/layout.json`**, not just the edited layer. It recomputes alpha bounds
for every piece. Changed bounds can change UV alignment and invalidate or misalign
maps, height maps and seam fits even if grid counts stay the same. Inspect the
proposed bounds first and preserve existing bounds where possible. To inspect
a source without writing files, use Pillow's
`Image.open(path).convert("RGBA").getchannel("A").getbbox()`, add the
script's two-pixel padding and canvas clipping, then compare with that slot's
`x`, `y`, `w`, and `h` in the current layout. Check every slot because the
script rewrites them all.

After preparing approved changes, let Godot import the pieces, then run
[build_character_scene.gd](../tools/build_character_scene.gd) as an editor
script, or from the project root run the Godot console executable with
`--headless --path . --script res://tools/generate_character.gd`. This
overwrites [character_generated.tscn](../scenes/character_generated.tscn);
do not edit it manually. [idle_character.tscn](../scenes/idle_character.tscn)
inherits it, and structural changes can affect inherited overrides. Reopen or
reload the scene if the editor still shows the old generated resource.

## Mesh and rig notes

- Mesh bounds and grids live in [layout.json](../art/layout.json); the
  builder creates vertex order and skin weights from them. The belly and leg
  position textures are per vertex: preserve topology and coordinate alignment.
- Shared shoulder/torso and shorts/thigh weights keep those seams attached;
  touch motion at the seams is
  shared or softened (see **Seams under touch** in character_rig.md). Fingertips use root
  weighting and wrists pivot around them. Preserve these relationships when
  changing weights or animating the bones. Breathing and bounce live in
  [idle_character.gd](../scripts/rig/idle_character.gd); side-lock tips have
  delayed motion, rather than a single rigid swing.
- Legs morph with their own maps only, with or without shorts. Preserve the leg height-map
  pressure shader and use the same target-art coordinates for hit testing.
- The head, eyes and mouth share the head bone. Contact on eyes/mouth is
  routed to the head, and `_follow_head` transfers head mesh deformation to
  the features. Preserve that attachment during cheek fullness, slaps and rubs.
- [character_interaction.gd](../scripts/rig/character_interaction.gd) handles
  hit testing, contact and seam behaviour.
  [character_shading.gd](../scripts/rig/character_shading.gd) owns height
  maps and pressure shading. A second belly polygon is drawn in front of the
  shorts; its geometry and pressure must stay synchronized with the original.
  A visible result alone does not prove the correct surface is hit.

## Focused verification

- Preview images, then in Godot: slider both ways and the three stage buttons, with each garment on
  and off, plus slap, rub and release at each stage. The preview does not compile the shaders.
- Tests (`<godot>` is the console executable): `--headless --path . --script
  res://tests/test_interaction.gd` and `test_seated_bounce.gd`; rendered ones need
  `--rendering-method gl_compatibility`. Some older tests treat `body_weight = 1.0` as stage 2;
  stage 2 is now `0.5`.
- A passing test does not prove the art looks seamless.
