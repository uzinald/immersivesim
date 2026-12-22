# Life sim handoff for a new chat

The five original milestones are complete. The current F5 build extends them with recurring days, June's personality and memories, outings, interactive rooms and a shared action wheel. The latest build includes the house plan, living room reverse camera and a stable seated June click target. No further feature has been selected. Ask what the creator wants to tackle next if the new chat only supplies this handoff.

## Working agreement

- Work directly in the local Godot 4.8 project. Preserve all existing local changes. **Perform no Git operations**, including status, branch selection, staging, commits, configuration or remote work. No pull requests. The creator handles all of it.
- Read the root [AGENTS.md](../AGENTS.md) first. Work directly without subagents unless explicitly requested. Inspect only relevant files, avoid broad scans and run focused checks.
- Read [life_sim_design.md](life_sim_design.md), [life_sim_agent_instructions.md](life_sim_agent_instructions.md) and [life_sim_prototype.md](life_sim_prototype.md). Report missing documents. The prototype describes the original scope. Use [life_sim_foundation.md](life_sim_foundation.md) for current controls, authoring and acceptance routes.
- Preserve the live June rig, clothing, weight morphs, original artwork and card game. Keep the life sim playable in its existing scene. The creator owns final art and writing. Keep drafts clearly identified, replaceable and editable. Update the matching guide when behavior changes.
- Prioritize believable everyday behavior and fluid play. Keep test controls behind F3. Avoid tuning ordinary play around debug shortcuts. Report files changed, launch steps, tests actually run, limitations and follow-up decisions. Only claim visual verification for views actually inspected.

## Launch and reproduce

**F5** starts [scenes/life_sim_prototype.tscn](../scenes/life_sim_prototype.tscn), as configured in project.godot. This supersedes the older main-scene note in AGENTS.md. **F3 → Rig / card playtest** opens the preserved test stage. Save first if needed. The separate dialogue mockups scene is an older comparison study.

1. On Thursday evening, click June's greeting or click June and choose to talk. Toggle **At work → Reply** repeatedly. Try returning via the center control too. The original answers should return without advancing the clock.
2. Choose **Bring up something else…** and catch up about work. Check that only the arrow appears until you click the stapler detail. Advance. Click **sandwich** to see the specific lunch joke. Choose it and check both the player's intent recap and June's reaction. Click the arrow or press Space to advance. Committed dialogue waits for the player.
3. Click the room name to see the house plan. Cross the living room, turn around and check the mirrored exits to the entry hall and kitchen. Hold Tab for targets. Click an object, or hold right mouse, drag toward an action and release. Try the stove, doorway, laundry basket and washer. Use the weekday for plans, the door for travel, the wall clock or Esc → Pass time for waiting and sleep, and Esc for pause, save and load.
4. For an interruption, use **F3 → Chat before alarm**, advance one line, excuse yourself, save, serve the soup and resume with June. Reload to try missing the deadline. For longer routes including both outings, follow the playtest guide.

## Where changes belong

All paths in this table are under [life_sim/](../life_sim/).

| Area | Files and responsibility |
| --- | --- |
| Simulation | `world_state.gd`, `simulation.gd`, `daily_cycle.gd` own time, activities, events, room locations, plans and day rollover. Keep the authoritative clock, seeded randomness and deterministic event ordering independent of UI. |
| June | `june_personality.gd` and `placeholder_household.json` cover decisions, preferences, habits, routine opportunities, costs and labels. Preserve independent plans and what she could actually witness. |
| Conversation rules | `conversation.gd` and `dialogue_intents.gd` resolve eligibility, interruptions, remembered subjects and reactions. `placeholder_dialogue.json` and `placeholder_intents.json` hold draft exchanges, specific prompts and reaction variants. `placeholder_followups.json` selects the lines and answers with optional subjects. |
| Live UI | `household_example.gd` connects room targets and controls to the simulation. `conversation_panel.gd` manages speech, subject focus and replies. `intent_panel.gd` draws the shared wheel and handles drag selection. |
| Rooms | `room_layout.json` holds the house plan, exits, per-room seats, prop anchors, hit rectangles, camera framing, clickable word aliases and small action costs. `placeholder_room.gd` draws scenery and effects. Earlier example camera keys in the household JSON are unused. |
| Persistence | `save_slot.gd` uses one manual slot at `user://life_sim.save`. Version 7 fingerprints household, dialogue and intent data. Editing those can invalidate old saves. Layout edits are separate. Daily plant and snack flags are optional for existing version 7 saves. Use isolated slots for tests. |

**Latest bug fix.** In `conversation_panel.gd`, `_pick("reset")` must set `focus` to the empty string. Only `detail/<subject>` selects a dictionary entry. Previously the bare control ID became a subject and `_layout()` tried to read `details["reset"]`. The rendered test now exercises both ways back to Reply and checks the clock and restored answers.

## Creative direction and remaining work

- Read [june_character.md](june_character.md) and [june_behavior_design.md](june_behavior_design.md) before writing or changing June. She and the player recognize each other from work and have barely spoken. Familiarity develops gradually. She becomes playful, quick to tease and easily flustered. Use casual young-adult dialogue with an anime influence. Keep jokes specific and let awkwardness and affection emerge through behavior. The [abridged interview](npc_personality_interview.md) is available for future NPCs.
- The creator wants actions grounded in the room, current line, relationship and recent events. Keep the meaning visible before selection and the result clear afterward. Avoid generic tone labels, a collapsed reply list and routine wrap-up or step-away controls. The current wheel is a playtest iteration awaiting further feedback.
- Use June and the creator's couch as style references. Vary camera angles and room scale. The kitchen is wide and the compact laundry is viewed diagonally through the doorway. [house_art.md](house_art.md) inventories all generated draft PNGs, their resolutions, individual redraws and placement instructions. Keep that list current. Open `scenes/living_room_study.tscn` with F6 for the standalone WASD walking and furniture study.
- June still uses her seated pose. Props stand in for several activities. Lighting uses tints, and long lines need checking in the fixed speech area. Full cooking, unique chore poses and final art and prose remain open. These are limitations, not an assigned next milestone.

## Verification

Run from the project root in PowerShell. Choose the smallest relevant check. The mouse playtest requires a display.

```powershell
Godot_v4.8-stable_win64_console.exe --headless --path . --script res://tests/test_life_sim.gd
Godot_v4.8-stable_win64_console.exe --path . --windowed --resolution 1152x648 --script res://tests/test_life_sim_playtest.gd
```

Append `-- --capture` to the rendered command for temporary screenshots in `$env:TEMP\life_sim_*.png`. After art changes, run the headless import command in AGENTS.md first. Existing clothing PNG loading warnings appeared during local playtests. Export behavior was not verified.

Both suites passed during the room and dialogue redesign. The rendered suite passed again after the Reply fix with zero failures. Those are historical results. Recheck affected paths after new edits.

## June's lighting

Press **L** in the house (also while dressing her) for sliders and colour pickers
for skin, clothes and hair, and the whole scene. "Save as default" writes
`life_sim/june_look.json`, loaded on start. "Revert" reloads it, "Built-in look"
uses the defaults in `life_sim/june_look.gd`, and "Old look" restores the previous
skin values (scene and clothing sliders return to their defaults).

`june_cel.gdshader` note: Godot multiplies `DIFFUSE_LIGHT` by `ALBEDO` itself.
Multiplying again ("Color depth" 1) is what made the skin muddy.
