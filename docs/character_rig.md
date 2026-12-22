# Character rig

For an agent-oriented guide to extending artwork stages and morphs, see
[art_morph_handoff.md](art_morph_handoff.md).

The test stage uses `scenes/idle_character.tscn`, an inherited copy of the
generated rig. Its 15 `Polygon2D` pieces are weighted to a `Skeleton2D`; the
idle controller moves the `*_fx` bones, not the polygons. The default motion is
a starting point, and the estimated joints and weights can be refined in the
Godot editor.

Edit or save overrides in `scenes/idle_character.tscn`, not
`scenes/character_generated.tscn`. To rebuild the generated base after changing
the art or generator, run `tools/build_character_scene.gd` as an editor script,
or run Godot with `--headless --path <project> --script res://tools/generate_character.gd`.
Regeneration overwrites the generated base; changes to its node structure can
also affect overrides in the inherited scene.

The breathing rate, strength, and independently timed head, arm, and leg shifts
are exported on the character's `params` resource. Arm controls solve the elbow
and wrist positions to keep the hands nearly planted; sleeve movement and hand
drift are adjustable there too.

## Playtest interaction

Use the bottom-left **Static**, **Breathing**, and **Bounce** buttons to
choose an animation. Breathing is the default. Bounce includes breathing and
repeats a push, a few settling bounces, and a rest. The fingertips and feet
stay planted as the wrists, arms, and shoulders lift. Chest, belly, and thigh
jiggle increases with the weight slider. The chest overlaps more of the shirt
hem on the down-bounce. The side locks bend with delayed tip motion, the ahoge
bounces, and the head and neck move subtly up and down.
Static stops idle movement
without disabling the sliders or touch interaction.
The upper torso and sleeves share shoulder weighting, and the covered upper
thighs share the shorts' hip weighting. See **Seams under touch** for how the
layers stay joined while being touched.

Left-click a visible body or clothing area to slap and trigger a brief recoil;
hold and drag to rub with a firmer, localized deformation.
Face contact is softer and moves the eyes and mouth with the head.
The contact follows the cursor across parts, and overlaps such as a sleeve over
an arm or the shirt hem over the belly can respond together. Contact is local
to the mesh and returns to rest after release. The shorts move exactly as the hips do, and the
hips bend slightly with the belly where their outlines meet. This is an approximate mesh fit, so extreme
poses or replacement artwork may still need rig or seam adjustments. There is
no finger graphic.

Press F1 for sliders controlling body weight, stomach fullness, and cheek
fullness. The weight slider is in pounds: stage 1 is 142 lbs, stage 2 is
180 lbs and stage 3 is 220 lbs, with a button to jump to each (`RigParams.STAGE_WEIGHTS_LBS`). Stage 1 uses the original artwork, and
stages 2 and 3 use the `w2` and `w3` artwork. These controls use approximate mesh and bone
deformations and stylized softness, not a medical or physically accurate tissue
simulation. Fullness makes the belly or cheeks firmer; weight changes the
response and body proportions. Weight does not change the head, neck, or
shoulders; cheek fullness remains independent. The chest grows by morphing to
its drawn stage-2 and stage-3 art. At stage 1 and zero fullness, the meshes retain
the original artwork's shape; any gaps present in the artwork are not corrected
by a rest-pose morph. The leg-opening curve in `scripts/rig/character_interaction.gd`
is a contour fitted to the current artwork, not cloth simulation; different
shorts artwork may require adjusting it.

Future art can be swapped with
`character.replace_surface_art("belly", replacement_texture)`. Replacement
textures must match the existing trimmed piece's dimensions and UV alignment.
The existing height maps and painted belly shading stay in use, so replacement
art must also align with them. A replacement is a single texture; only art listed in the manifest or
`clothing.json` morphs between weight stages.

## Seams under touch

All of these are in `scripts/rig/character_interaction.gd`. Positions are in
2600x3600 art coordinates and are fitted to the current artwork.

| Seam | Behaviour | Constants |
|---|---|---|
| Shoulders, armpits | Arm and torso move together, on the arm's mesh, taking part of the touch | `SHOULDER_GIVE`, `ARMPIT_*` |
| Belly top to torso | Both move together across a narrow band | `TOP_WELD_Y`, `TOP_WELD_GIVE` |
| Waist of hips and shorts | Mostly stiff; the belly moves freely over it | `WAIST_STIFF_*` |
| Hip outline to belly | Bends part of the way with the belly near each junction | `HIP_JUNCTIONS`, `JUNCTION_*` |
| Leg openings | Hips and legs are pinned along a fitted curve | `_leg_opening` |

Base hips are drawn under the jean shorts and morph exactly as they do bare.

## Shading and height maps

The character applies soft, warm shadows from the hair onto the face and the
head onto the neck, sampled from the existing layer silhouettes. The painted
belly shading layers (`art/parts/belly/belly_base_w1_shading.png`,
`..._w2_shading.png` and `..._w3_shading.png`) are sampled on the belly mesh, preserving their colors and
transparency. Keep them aligned to the original 2600×3600 art canvas when editing
them.
Hair and head rotation also adjusts the corresponding cast shadows; this is
an approximation of the rigged layers rather than a full 3D shadow simulation.

The grayscale images in `art/height_maps` describe the belly, clothed chest
(`chest`), and upper legs (`leg_left` and `leg_right`). They use the corresponding
piece's normalized UV coordinates and deform with its weighted mesh. The
existing chest and leg shading is preserved at rest. The maps are starting
approximations and can be edited; `tools/generate_height_maps.gd` regenerates
and overwrites them.

Future interactions can set one pressure point per part:

```gdscript
character.set_surface_pressure("belly", Vector2(0.5, 0.55), 120.0, 0.6)
character.set_surface_pressure("belly", Vector2(0.5, 0.55), 120.0, 0.0)
```

The arguments are the part name, normalized texture UV, radius in original
sprite pixels, and depth from 0 to 1. Update the UV as a contact moves; depth
zero clears it. This changes height-derived lighting over the painted belly
shading, not the mesh or collision shape. Mouse interaction uses the deformed
mesh to find the corresponding UV.

In the test stage, use the scroll wheel to zoom, move the cursor to a window
edge to pan, or hold and drag the middle mouse button to pan.
The room and couch are placeholder scenery drawn by `scenes/test_scenery.gd`.

## Weight artwork transition

The body weight slider morphs the drawn art continuously through stage 1 (142 lbs), stage 2
(180 lbs) and stage 3 (220 lbs): meshes change shape, ink lines and hard edges move as one, and soft
shading crossfades. The belly also moves in front of the shorts along a curved waistband reveal
(complete by stage 2), and pressure shading stays active. Everything about the maps, ink data and
rebuild scripts is in [art_morph_handoff.md](art_morph_handoff.md).
