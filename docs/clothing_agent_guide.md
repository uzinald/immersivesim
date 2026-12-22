# Adding a clothing item (guide for agents)

Read this first. Adding an item is **art + JSON only**. Do not edit anything in `scripts/`,
`shaders/` or `tools/character_scene_builder.gd`; if the item seems to need that, stop and report
what is missing. Reference for every option: `docs/clothing.md`.

You cannot run Godot here. You can run the Python tools. Always finish with
`python tools/validate_clothing.py` (must print 0 errors).

## 1. Decide the item (write this down before touching files)

| Question | Answer format |
|---|---|
| Slots it occupies | any of `torso chest arms belly hips thighs lower_legs` |
| For each body part it covers | `replace` or `overlay`, and why |
| Draw order | which parts it sits above/below |
| Looseness | follows the body tightly, or hangs and lags |

Equipping an item removes any worn item that shares a slot. Slots only decide conflicts; they do
not change how anything is drawn.

Choose the piece kind per body part:

- **overlay**: a new layer on top of the body (sweater, jacket, skirt over legs). Needs
  one PNG, plus optional w2 art and maps if it changes with weight. Does not change the body art
  underneath. **Prefer this** when the garment can sit on top.
- **replace**: swaps the body part's own art because the garment must be drawn instead of the
  part (pants replace the legs). Needs a w1 and w2 drawing of the part
  and a morph map. Works for `hips`, `belly`, `leg_right`, `leg_left`.
  Not supported yet: replacing `chest`, `head`, `neck`, `torso`, arms (use overlays).

An item can mix both (pants = replace on `hips`, `leg_right`, `leg_left` plus an overlay belt).

## 2. Art rules (all items)

- Every image is a **2600x3600 transparent RGBA PNG** at the same position as the base body art.
  Draw over the existing body at the same scale; trimming is automatic.
- Separate pieces move separately: draw the sweater body, each sleeve and the chest as separate
  images if they must move differently.
- Weight stages: `w1` is body stage 1 (142 lbs), `w2` is stage 2 (180 lbs; stage weights live in
  `RigParams.STAGE_WEIGHTS_LBS`), `w3` is stage 3 (220 lbs). A part that changes
  with weight needs all three drawings, with the same garment, same pose.

## 3. Recipe A: overlay piece

1. Save the art as `art/clothing/<item>/<piece>.png`.
2. Add the piece to the item in `art/clothing.json`:

```json
"sweater": {
  "label": "Sweater",
  "slots": ["torso", "chest", "arms", "belly"],
  "pieces": [
    {"kind": "overlay", "id": "body", "texture": "res://art/clothing/sweater/body.png",
     "layer": {"above": "belly", "below": "chest"},
     "weights": {"from": "torso", "freedom": 0.6, "pin": {"edge": "top", "extent": 0.2}},
     "follow": [{"part": "torso", "strength": 0.9}, {"part": "belly", "strength": 0.7}],
     "lag": 0.08},
    {"kind": "overlay", "id": "sleeve_r", "texture": "res://art/clothing/sweater/sleeve_r.png",
     "layer": {"above": "arm_right"}, "weights": {"from": "arm_right"}},
    {"kind": "overlay", "id": "sleeve_l", "texture": "res://art/clothing/sweater/sleeve_l.png",
     "layer": {"above": "arm_left"}, "weights": {"from": "arm_left"}},
    {"kind": "overlay", "id": "chest", "texture": "res://art/clothing/sweater/chest.png",
     "layer": {"above": "chest"}, "weights": {"from": "chest", "pin": {"edge": "top", "extent": 0.3}}}
  ]
}
```

For weight 3 and clean lines mid-morph, also follow [art_morph_handoff.md](art_morph_handoff.md)
(`next_texture_2`, `landmark_map_2`, `ink`). New part *replacements* have no line morphing until added
there.

An overlay that changes with weight can add `next_texture` (full-canvas w2 PNG) and `landmark_map`
(the morph map that aligns it). A waist-covering overlay also sets `reveal_map`: the belly's front
pass is then drawn above it and the belly is revealed above the waistband.

Choosing values:

| Setting | Use |
|---|---|
| `weights.from` | the body part the garment covers: `torso chest belly hips leg_right leg_left arm_right arm_left` |
| `freedom` | 1 = moves exactly like that part; 0.3 to 0.7 = looser, cloth hangs; 0 = rigid on `rigid_bone` |
| `pin` | top edge of anything that hangs from the body (collar, strap, waistband): `{"edge": "top", "extent": 0.2}`. `extent` is the fraction of the piece that eases from fully pinned to free |
| `follow` | parts the garment sits over; it copies their deformation (belly pushed or grown). `strength` 1 = glued, 0.5 = half. Skip for garments that should ignore the body |
| `lag` | seconds of trailing, 0.05 to 0.15 for loose hanging cloth. **Never** on cloth that must cover a body part (a bust, a hip): it falls behind and the body clips out from under it |
| `slack` | `{"up": 0.8}` for cloth that the body part should be able to rise out of (a neckline or rim): the part's upward motion is mostly not followed, while down and sideways motion always is, so the cloth stretches with the part. Pair with `freedom` 1 and `follow` strength 1 |
| `layer` | `{"above": part}` / `{"below": part}` / a number. Existing: arm_right 8 (and arm_left 9), torso 10, hips base 30, legs 40/41, belly 50, jean shorts 55, chest 60, neck 70, head 80. Per weight stage: `{"w1": ..., "w2": ...}` |
| weight stages | follow the project rules in `AGENTS.md`: one overlay with `next_texture` + `landmark_map`; never `stage` |

Rules of thumb: the part of a garment that attaches to the body (neckline, waist) is `pinned`; the
free hem is not. A garment over the belly should `follow` belly. Things drawn above the chest need a
number above 60 or `{"above": "chest"}`.

## 4. Recipe B: replace piece (hips, belly, legs)

1. Save the art, full canvas:
   `art/parts/<part>/<part>_<variant>_w1.png` and `..._w2.png`
   (for example `art/parts/leg_right/leg_right_pants_w1.png`).
   Belly variants may also include painted shading: `..._w1_shading.png`, `..._w2_shading.png`.
2. Register the variant in `art/manifest.json` under `slots.<part>.variants`:

```json
"pants": {
  "stages": {"w1": "res://art/parts/leg_right/leg_right_pants_w1.png",
             "w2": "res://art/parts/leg_right/leg_right_pants_w2.png"},
  "layer": {"w1": 41},
  "traits": ["follows_body"]
}
```
   `layer` is optional (default: the part's own). Hips variants that should draw above the legs and
   belly use a high layer (55 is the jean-shorts overlay). `"traits": ["follows_body"]` marks a hips
   garment worn over the belly: it feels firmer and touches above the waistband go to the belly. It
   does not make the garment copy belly or leg motion; it moves as the hips do. Do **not** change
   `active_outfit` or `outfits`.
3. `python tools/prepare_pieces.py` (trims the art and updates `art/layout.json`).
4. `python tools/make_variant_maps.py <part> <variant>` writes `art/morph_maps/<part>_<variant>.png`,
   the weight-1 to weight-2 mapping. Legs use silhouettes automatically; use `--method flow` for
   garments whose shape differs from the leg silhouette (baggy pants). Without the map the part still
   works but will not change with weight.
5. Add the piece; the manager finds the weight-2 art in the manifest and the map by name:

```json
{"kind": "replace", "target": "leg_right", "variant": "pants"}
```
   Optional keys (paths) override the defaults: `next_art`, `landmark_map`, `height_map`,
   `reveal_map` (hips only: where the belly is drawn over the waistband), and for belly variants
   `shading`, `next_shading`, `line_first`, `line_next`.
   If you write `"traits"` or `"response_scale"` in the piece they override the manifest's.
6. Do each affected part: `leg_right` and `leg_left` are separate pieces (and separate art).

Never name a variant `base`; that is the bare body and what unequipping restores.

## 5. Finish

```
python tools/validate_clothing.py
```

Fix every error. Read each warning: "no landmark map" means the part will not morph.
Then hand over: list the files you created, and ask the user to open the test stage, select the item
in the Equipment inventory, and send screenshots at stage 1 (142 lbs), stage 2 (180 lbs), and with the belly pressed.
You cannot judge cloth by reading the JSON, so tune `freedom`, `pin`, `follow` and `lag` from
their screenshots, changing one value at a time.

## 6. Common mistakes

| Symptom | Cause |
|---|---|
| Garment floats off the body when it moves | `freedom` too low with no `pin` on its attachment edge, or `weights.from` is the wrong part |
| Body part pokes out from under the cloth at the sides or bottom | cloth that must cover it needs `freedom` 1, `follow` strength 1 and no `lag`; add `slack` if the part should still rise out of it |
| Garment stays flat while the belly moves | missing `follow` for belly, or `strength` too low |
| Seam detaches at the neckline | the top edge needs `pin`; raise `extent` |
| Pants turn into bare legs as weight rises | no w2 art for the variant, so the manager used none; add stage `w2` (180 lbs) and the map |
| Layer order wrong | use `above`/`below` on the right neighbour, or a number between the layers above |
| Item removes something unexpected | slot overlap: check the other item's `slots` |
| Validator: "no variant for part" | you skipped step 2 or 3 of recipe B |

## 7. Do not

- edit scripts, shaders or the generated scene
- change an existing item or `outfits` when adding another
- put the same slot on two `default_equipped` items
- ship art that is not 2600x3600 RGBA
