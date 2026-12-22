# Clothing

Items live in `art/clothing.json`; `scripts/rig/clothing_manager.gd` equips them and
`ui/clothing_menu.gd` is the test-stage wardrobe drawer (press `I` to toggle, Esc closes). It is a
frosted-glass panel (`shaders/frosted_panel.gdshader`: blurred backdrop, `rgba(25,25,35,.75)` tint,
thin gold rim, soft shadow) on the left third of the screen, with slanted category tabs (Tops,
Bottoms, Socks/Legs, Accessories) beside a two-column list of item cards with large thumbnails.
While it is open the stage pans and fits the character into the free right two thirds
(`_view_area()` in `scenes/test_stage.gd`, driven by the menu's `opened_changed` signal). Click a card
to put an item on or take it off; worn cards carry a gold border and a WORN badge, and hovering a
card says which worn items it would swap out. An item's thumbnail is all of its art pieces stacked
together (sweater body, chest and sleeves); `ui/item_icon.gd` builds it.

An item's tab is its optional `"category"` (`tops`, `bottoms`, `legs`, `accessories`); without one
it follows the item's primary slot (`ClothingManager.CATEGORY_BY_SLOT`). From code:
`character.get_clothing().equip("jeanshorts")`, `.unequip(id)`, `.toggle(id)`, `.is_equipped(id)`,
`.inventory_ids()`, `.occupant("hips")`, `.item_category(id)`, `.item_icon_layers(id)`; the
`equipment_changed(item_id, equipped, displaced)` signal fires on changes.

## Slots

`torso, chest, arms, belly, hips, thighs, lower_legs` (list in `clothing.json`). An item's `slots`
is what it occupies. Equipping an item removes every worn item that shares a slot, so a dress with
`["torso", "chest", "hips"]` takes off jean shorts (`["hips"]`). Slots are about occupancy only;
how an item looks is decided by its pieces. Optional `primary_slot` on an item picks the slot that
decides its default wardrobe tab (default: the first entry of `slots`). Optional `hide_parts` lists
body parts that are not drawn while the item is worn; they are made transparent instead of
invisible, so they keep deforming and stay touchable under the garment.

## Pieces

**replace** swaps a body part's polygon for another manifest variant of it (`leg_right` -> `pants`,
...). Supported parts: `hips`, `belly`, `leg_right`, `leg_left`. Variants and their layers come from
`art/manifest.json` / `layout.json` (see `docs/clothing_agent_guide.md`). Unequipping restores the
`base` variant and its original weight-2 art. The variant's weight-2 art, painted shading and morph
map are found from the manifest and the name `art/morph_maps/<part>_<variant>.png`; keys in the piece
override them: `next_art`, `landmark_map`, `height_map`, `reveal_map` (hips: where the belly is
drawn over the waistband), and for belly `shading`, `next_shading`, `line_first`, `line_next`. Stage 3
uses `next_art_2`, `landmark_map_2`, and for belly `next_shading_2`, `line_third`. A
variant without weight-2 art and a map simply stops morphing (a variant never inherits the base
body's weight-2 art). Optional keys: `traits`, `response_scale`, `layer`.

**overlay** adds a new skinned layer:

```json
{
  "kind": "overlay", "id": "body",
  "texture": "res://art/clothing/sweater/body.png",
  "layer": {"above": "belly", "below": "chest"},
  "weights": {"from": "torso", "freedom": 0.6, "rigid_bone": "spine_chest",
              "pin": {"edge": "top", "extent": 0.25}},
  "follow": [{"part": "torso", "strength": 0.9}, {"part": "belly", "strength": 0.6}],
  "lag": 0.08
}
```

- `texture`: full 2600x3600 canvas art (it is trimmed automatically), or an already trimmed image
  with `x` and `y`. `grid` sets the mesh resolution (default: the weighting slot's grid).
- `next_texture(_2)`, `landmark_map(_2)`, `ink`: optional weight-2/3 art, maps and line data (see
  [art_morph_handoff.md](art_morph_handoff.md))
- `next_texture` + `landmark_map`: optional weight-2 art for the overlay and the map that aligns it
  with the body (same map format as body parts). The overlay morphs with `body_weight` while its
  mesh keeps following the body. `reveal_map` marks an overlay as a waist cover: the belly's front
  pass is drawn above it and the belly is revealed above the waistband.
- `layer`: a number, `{"above": part}`, `{"below": part}`, or per weight stage
  `{"w1": ..., "w2": ...}` (the stage flips at `body_weight` 0.25, about 161 lbs with the current
  stage weights). Defaults to just above the
  weighting slot. Existing layers: arms 8/9, torso 10, base hips 30, legs 40/41, belly 50,
  jean shorts 55, chest 60, neck 70, head 80.
- `weights.from`: whose bone weighting to copy (`torso`, `chest`, `belly`, `hips`, `leg_right`,
  ...). `freedom` is how much of it is used: 1 moves like that body part, 0 is rigid on
  `rigid_bone`. `pin` holds an edge (`top`, `bottom`, `left`, `right`) fully on a bone (default
  `rigid_bone`), easing off over `extent` (fraction of the piece), e.g. a collar or waistband.
- `follow`: body parts whose current deformation (belly pushed or grown by weight, touch)
  is copied onto the overlay, `strength` times, where the overlay lies over that part (fading out
  over `fade` px beyond its edge; where parts overlap the result is averaged). The pinned edge
  doesn't follow. `lag` (seconds) smooths it so the cloth trails the body a little.
- `slack`: `{"up": 0..1}` lets the body part rise out of the cloth: that share of the part's own
  upward motion (jiggle, drag) is not followed, so the cloth stays while the part comes up through
  it. `edge` (fraction of the width, e.g. 0.2) fades the slack to 0 toward the left and right
  edges so a curled rim keeps holding the part in there. Down and sideways motion is always followed, so the cloth stretches with the part and
  nothing clips underneath. Use with `weights.freedom` 1 and `follow` strength 1.
- Overlays weighted from an arm (`arm_right` / `arm_left`) follow that arm's deformation automatically
  (rubbing, slapping), so sleeves and gloves move with the arm; give the piece its own `follow` list
  to change that (an empty list switches it off).
- `traits`, `grid`.

An overlay with weight-2 art sets `next_texture` and `landmark_map`, and morphs continuously. See
the project rules in `AGENTS.md`; the `stage` key swaps art abruptly and should not be used.

Half sweater as described: four overlays in one item. Body: layer above belly and below chest,
follow torso and belly. Arms: `{"above": "arm_right"}` (one per arm), weights from `arm_right` /
`arm_left`. Chest: `{"above": "chest"}`, weights from `chest` with `freedom` 1 and a `pin` on top.
Long pants: slots `hips,
thighs, lower_legs`, with `replace` pieces on `leg_right`/`leg_left`
and `hips` and/or overlays weighted from the legs. Dress: slots `torso, chest, hips`.

## Notes

- Overlays are cosmetic: touching the character still hits the body part underneath, and the
  overlay follows through `follow`.
- Replace pieces on chest, head, neck, torso and arms are not supported (use overlays).
- The belly variants use their own painted shading and line maps.
- `"touch_only": true` makes an overlay follow touch motion without the weight shape, for art already
  drawn at its size. Jean shorts follow only `hips`, so that they move exactly as the hips do; the
  hips' waist behaviour is set by the `WAIST_` and `JUNCTION_` constants in `character_interaction.gd`.
- Morph-editor sculpts of a part are remembered per variant (pants offsets come back when they are
  re-equipped).
- Starting state: the generated scene contains the base body pieces; the manager equips
  `default_equipped` items on top. Jean shorts and the half sweater are equipped by default.
- `tests/test_clothing.gd` covers swapping, draw order and slot conflicts.
