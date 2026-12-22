# Life sim agent instructions

Read `life_sim_design.md` for decisions and open questions, and `life_sim_prototype.md` for the current slice, defaults and acceptance checks. Read the project's existing instructions and relevant code before changing anything. Treat proposals as provisional. Keep changes small and avoid deciding unfinished mechanics on the creator's behalf.

## Ownership and scope

- The creator writes all final dialogue and produces all final art. Agents implement code, tests and clearly marked placeholders.
- Keep placeholders easy to find and replace without code edits. Do not overwrite authored assets or writing.
- Do not create GitHub branches, commits, pull requests, pushes or other remote changes. Work locally and return files when requested.
- Reuse existing Godot systems and conventions where practical. Do not rewrite unrelated code.

## Simulation and behavior

- Separate world state, action selection, presentation and authored content. Use stable IDs to connect them.
- Give NPCs their own plans, preferences, needs and relationships. Let them act and affect one another without waiting for the player.
- Choose actions from valid opportunities using context and priorities. Respect commitments, availability and interruptions. Avoid rigid chains and random choices that ignore circumstances.
- Track what a character could actually observe or learn. Keep important promises and consequences across days.
- Resolve competing actions and shared resources consistently. Recheck conditions when an action begins and when it completes. Give blocked plans a fallback or expiry.
- Advance ongoing activities during travel, waiting and time skips. Preserve deadlines, consequences and important story beats. Avoid repeatedly triggering the same scene.
- Keep rules and tuning values in a small, documented location. Add complexity only when a concrete scenario needs it.

## Content and authoring

- Store dialogue, scene definitions, conditions, effects and visual references in editable data or Godot resources where practical.
- Use stable, descriptive IDs and validate missing references. Mark placeholder text and art explicitly.
- Provide sensible visual fallbacks for missing poses or expressions. Make it easy to replace art for each outfit and weight stage.
- Keep important dialogue authored. Select among appropriate lines using context, recent use and story state. Allow silence and natural follow-ups.
- Document where to edit content, how to add an entry and how to preview it. Prefer a small working example over a large template system.

## Debugging and testing

- Make simulation runs reproducible with a seed and a controlled clock. Log decisions, relevant conditions and rejected alternatives in a development mode.
- Provide a lightweight way to inspect NPC plans, location, pending events and known facts. Keep debug UI out of normal play.
- Add focused tests for scheduling conflicts, interruptions, forgotten tasks, repeated dialogue, blocked plans and save/load continuity.
- Simulate several days with different seeds and player routines. Include time skips and boundary cases around appointments and simultaneous activities.
- Run the smallest relevant checks first. Use headless Godot tests where possible and a rendered check for visual or interaction changes. Report what ran and what remains unverified.
- For each feature, leave clear instructions for previewing placeholders and checking the player-facing result. Include any known limitations.

## Implementation order

1. Follow the build order in `life_sim_prototype.md`. Start with a controlled clock and simulation tests.
2. Add the isolated playable scene and replaceable placeholders. Preserve the existing test stage.
3. Verify the acceptance checks and inspect traces before expanding content.
4. Add authoring support and more scenarios only as the foundation proves useful.
