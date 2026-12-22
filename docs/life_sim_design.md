# Life Sim Design Notes

A living record of decisions and open ideas. Update this document as the design develops.

## Story and tone

- Mix workplace comedy with cozy domestic life. The exact balance can develop later.
- The opening uses a romcom premise. The company announces that coworkers will live together as a teamwork program. The explanation can stay simple.
- Introduce June when the player catches her hiding in a supply closet eating snacks. She is embarrassed to be found out, with mild tsundere qualities.
- The player is a silent stand-in. No player sprite, spoken dialogue or internal monologue. Choices can express intent.
- Important scenes such as the introduction can have longer, carefully paced dialogue. Routine dialogue uses contextual remarks, broad topics and short conversations.

## World and interactions

- Outside work, the player generally chooses what to do. Characters and situations follow their own schedules.
- Characters can approach the player or be approached. Interactions can offer choices and lead directly into activities.
- Story scenes can take over when they happen. Urgent events are harder to ignore than casual ones.
- Ignored opportunities can expire, wait or change depending on the situation.
- Example: June stands by the fridge. The player can help cook, take over, suggest takeout or leave her to it. She may eventually cook on her own.

## Time

- Use a hybrid clock. Idle time advances slowly.
- Travel can be selected directly, skipping the walk and advancing time by the trip duration.
- Fixed commitments such as work start and shop closing times coexist with flexible character routines.
- Activities may take simulated time. The exact balance between real-time interaction and action-based time is still open.
- Activities can run simultaneously. The player can leave a simmering pot to do something else and risk forgetting it.

## Hands-on activities and automation

- Start with manual preparation for recipes. Automation can eventually produce a recipe up to the highest quality the player has achieved manually.
- Manual preparation remains available for experimentation and improving quality.
- Ongoing processes can have consequences when unattended. For example, stew may overcook while laundry simply finishes and waits.
- Use a combination of environmental cues and reminders to help players track activities.

### Possible unlocks

These are ideas to explore, with requirements still undecided.

- Require a cooking skill level, quest or book to unlock automation.
- Offer a kitchen timer or phone app as a purchase or unlock.
- Decide which cues and reminders are available by default and what upgrades add.

## Work

- The card game was designed to represent actual work. Its fit with the overall life sim is still open.
- Office interactions and events can occur before work, after work, at lunch or occasionally in place of regular work.
- Decide how work is played after establishing the overall pace and what can be skipped.

## View and interaction

- Use 2D first-person views. Click to move through hallways and between rooms.
- Objects are clickable when their current state permits an interaction.
- Some objects act immediately. Clicking a lamp can toggle it.
- Some objects open a closer view. Clicking the stove opens the stove view for hands-on cooking.
- Furniture can change the viewpoint within a room. Clicking the couch might move the view to a seated position.
- Combine room views with focused interactions to keep art needs manageable. Exact layouts and navigation details remain open.
- Use a mix of hover feedback, contextual actions and visual cues for interactable objects. The exact UI is undecided.

## June's art workload

- June can change weight and outfits over time.
- Use reusable poses and stage activities with furniture and props. Start with front standing and one seated pose. Add side views when useful.
- Avoid walking animations and unique poses for every activity.
- Show June when entering and leaving an activity, then focus on the hands-on close-up. She can speak from offscreen during it.
- Reserve special illustrations for rare story moments if worthwhile. The exact pose set and scene transitions remain open.

## Story scene presentation

- Keep June in the room view for ordinary conversations. Change to a closer view for important moments using the same base poses and expressions.
- Use offscreen dialogue when June is elsewhere or the player is focused on an activity.
- Use small dialogue for casual exchanges and larger textboxes for longer story scenes. The precise layout remains open.

## Everyday dialogue

- Use contextual remarks, short conversations and longer authored scenes for major moments.
- Give June a list of available topics when the player approaches her. Avoid forcing a contextual remark every time.
- Topics can come from current activities, recent events, upcoming plans and remembered experiences or follow-ups.
- An immediate activity can take priority. If June is about to cook, dinner can be the first topic offered while other available topics remain accessible.

### Conversation initiation

- June can wait, call out or start talking depending on urgency, mood and what the player is doing.
- Ordinary conversations usually allow the player to finish the current action.
- After postponing, June may approach again at a natural opportunity or leave the subject in her topic menu. Importance and circumstances determine which.

### Urgent interruptions

- If something urgent comes up during a conversation, offer a way to excuse the player, such as checking the stove.
- A character who notices the cue can pause the conversation and mention it.
- Allow the conversation to resume if the player returns soon enough. The exact return window and time behavior remain open.

### Topic selection

- When the player initiates, offer broad topics such as work, plans, home or hobbies.
- June can choose a specific recent event or memory within the topic and can initiate conversations herself.
- She might greet the player on arrival and bring up something on her mind. Exact topic selection rules remain open.

## Story progression

- Mix scheduled, random and progress-based events. An event can combine these conditions.
- Some events happen on a fixed date, such as a company vacation.
- Story objectives can be completed at the player's leisure or within a time window.
- The main story can allow downtime. How long each event can wait depends on its purpose.
- Plan for a main narrative with a meaningful ending and continued open-ended play afterward.
- Include multiple long-term story threads alongside the main one. Leave room to add further stories.
- Let threads develop independently or connect where useful. Requirements and crossovers depend on the story.

## Objectives and the phone

- Use a mix of quest-log objectives and less explicit discoveries, depending on the objective.
- Some events require one or more objectives to be completed before they begin.
- Some objectives or events may be secret. Their discovery and hint rules remain open.
- The phone will serve several functions, including calendar information, messages and reminders. Its exact layout remains open.

## Day pacing

- Keep uneventful days relatively short.
- Let players spend more time on the systems they enjoy.
- Allow fast-forwarding to the next scheduled event.
- Unlock faster ways to handle or skip familiar activities as the player progresses.
- Start with guided learning, move toward a familiar daily rhythm, then let players focus on the systems they prefer.
- Players must learn how to perform each mechanic before unlocking ways to skip it.
- Shortcuts can be earned through repeated practice, quests, events or NPC relationships, where appropriate.
- Exact unlock requirements and what to summarize during a time skip remain open.

## Teaching mechanics

- Introduce important mechanics through story scenes.
- Teach smaller mechanics through contextual guidance on first use.
- Require a basic successful attempt to mark a mechanic as learned.
- Keep instructions available as an optional phone reference afterward.

## Pacing questions

- How much time should a typical playable day take?
- Which activities should be manual, assisted, summarized or skipped?
- How can the game introduce systems gradually and keep familiar activities worthwhile?
- How much of the day should work occupy?

## Systems and meaningful choice

- Connect time, money, skills, relationships, home, work and story through shared consequences.
- Progress can be personal, social, material or narrative. Improvements can create options in several areas.
- Let player actions affect characters' routines, responses and future behavior in believable ways.
- Use interactions between systems to create emergent situations and meaningful choices.
- Keep relationships meaningful beyond mechanical rewards.

## Production constraints

- One developer creates all final art and writing. Agents handle coding and may provide easily replaceable placeholders.
- Keep placeholder dialogue and assets easy to locate, replace and refine.
- Characters and the world should continue acting independently of the player and influence one another.
- Favor believable behavior and natural transitions across systems. Avoid rigid, visibly scripted sequences.
- Design and test interactions carefully across combinations of state, schedules and player choices.

Agent implementation guidance is in `life_sim_agent_instructions.md`. The first playable slice and its acceptance checks are in `life_sim_prototype.md`.

## Character references

- [June's character reference](june_character.md) covers her background, voice, habits and relationships.
- [June's behavior design](june_behavior_design.md) connects the interview to autonomous choices, memories and scene checks.
- [Short NPC interview](npc_personality_interview.md) provides a reusable two-round questionnaire and profile template for other characters.

## Design priorities

Establish the broad game structure and progression before deciding individual interactions, minigames or tutorial behavior. Combine approaches where they fit each situation; avoid rigid rules for every system.

Open questions include specific long-term goals, activity timing, topic availability and how work fits into the pace of play. Specific story arcs, locations and activities can be designed later.
