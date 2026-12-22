# immersive-sim

Godot 4.8 (Forward Plus) 2D character rig: cut-out art, soft-body touch deformation, three weight
stages and layered clothing. Main scene: `scenes/house.tscn`. Seated June: `scenes/test_stage.tscn`.

Read this file first, then open only what your task needs. Don't scan the whole project.

## Resource use, testing and delegation

Apply these defaults to every chat and task in this project.

- Work directly. Automatic delegation is disabled. Use subagents only when the
  user explicitly requests them for the current task. Complexity alone never
  authorizes delegation.
- Choose the least costly approach that preserves accuracy. Read only relevant
  files, reuse findings and keep tool output focused. Avoid repeated inspections,
  redundant edits and unnecessary artifacts.
- Skip unnecessary testing. Use the smallest check that can catch a likely
  regression. For simple documentation edits, reviewing the change is enough.
  Rerun checks only when a change or new evidence warrants it.
- For complex work such as body morphs, spend extra effort when cutting corners
  would significantly reduce accuracy. Follow the relevant visual, seam and
  in-between weight checks below.

## Where things are

| Task | Start here |
|---|---|
| Touch, jiggle, hit testing, seams | `scripts/rig/character_interaction.gd` |
| Clothing, overlays, layer order | `scripts/rig/clothing_manager.gd`, `art/clothing.json`, `docs/clothing.md` |
| Shading, shadows, pressure dents | `scripts/rig/character_shading.gd`, `shaders/` |
| Frame loop, idle motion | `scripts/rig/idle_character.gd` |
| Tunable settings and sliders | `scripts/rig/rig_params.gd`, `ui/tuning_panel.gd` |
| Rig overview and seam table | `docs/character_rig.md` |
| Card minigame (rules, cards, fights) | `docs/card_game.md` |
| Recolouring art, or a recoloured garment | `docs/rebuild_art.md` (`tools/rebuild_art.py`) |
| Morphing new clothing by hand, editor changes | `docs/morph_editor.md` |
| Adding a garment | `docs/clothing_agent_guide.md` (data and art only, no code) |
| Adding 3D clothing to June | `docs/june_clothing.md` |
| Anything that changes with weight (art, maps, morph shaders) | `docs/art_morph_handoff.md`, read it first |

## Commands

Run from the project root. `<godot>` is the Godot console executable.

```
<godot> --headless --path . --import                                  # first run, or after art changes
<godot> --headless --path . --script res://tests/test_interaction.gd  # a headless test
<godot> --path . --rendering-method gl_compatibility --script res://tests/test_shorts_seams.gd
<godot> --headless --path . --script res://tools/generate_character.gd
python tools/validate_clothing.py                                     # after editing clothing data
```

These tests need a rendering device, so don't use `--headless`: `test_character_shading`,
`test_idle_playtest`, `test_interaction_render`, `test_playtest_navigation`, `test_rig_render`,
`test_shorts_seams`. Run only the tests related to your change.

## Rules

- Never edit `scenes/character_generated.tscn` by hand. Regenerate it.
- Don't open `.godot/`, or read large PNGs and the generated scene unless the task needs them.
- Keep the original art in `art/parts/` intact.
- Art coordinates are on a 2600x3600 canvas. Seam constants are fitted to the current art.
- `.gitattributes` enforces LF line endings.
- Always work directly on `main`. Never create or switch branches. The user runs `git yeet` from `main`. Keep changes small and update the matching doc when behaviour changes.
- Say what you ran and what you didn't. A passing test doesn't prove the art looks seamless.

## Project rules (apply to every part and garment without being asked)

1. **Every drawn weight stage morphs.** A part or garment with `w2`/`w3` art blends continuously
   with landmark maps and line morphing (`docs/art_morph_handoff.md`). Never scale it up instead,
   swap sprites at a threshold, or crossfade lines or hard edges (straps, outlines, hems).
2. **Clothing drawn on top never changes what is under it.** The body part keeps the same art,
   mesh, morph and draw behaviour as when bare. A garment is one overlay with `texture`,
   `next_texture(_2)`, `landmark_map(_2)` and `ink`. No `stage` pieces, no stand-in "under" sprites, and no body
   maps bent to fit a garment.
3. **Only real replacements hide or replace a part** (the garment art includes the body, like the
   bikini top). They morph the same way, and the hidden art must stay hidden at every weight.
4. **A morphed mesh and its art must use the same offsets.** Blending a part's mesh toward another
   part's map (as the legs once did toward the shorts) breaks the outline mid-morph.
5. **Check in-between weights** (25, 50, 75%), not just the two stages, with clothing on and off.

## Seam behaviour (intended, don't "fix")

- The belly moves freely at the waist. The hips and shorts are mostly stiff there, and their outline
  bends only part of the way with the belly. Don't weld the whole waist: it made the hips jiggle too much.
- Jean shorts move exactly as the hips do. They don't follow the belly or legs on their own.
- Base hips and legs morph the same with or without the shorts.
- The belly top/torso and the shoulders move together, but must not be completely stiff.
- When touching seam code, check all three weight stages, shorts on and off, and that the art returns
  to rest after release.

## Performance

Deformation runs per vertex in GDScript every frame. Cache anything that doesn't change between
frames (mesh lookups, morph-map samples), and avoid searching a mesh inside a per-vertex loop.

## Card game

After any change to cards, policies or consumables in `minigame/data/`, run
`python tools/sync_card_sheet.py` and commit the updated spreadsheet with the change.
Keep the card set at 120 or fewer.
