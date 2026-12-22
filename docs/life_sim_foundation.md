# Life sim playtest • recurring days

Press F5 for the life sim. Use **F3 → Rig / card playtest** for the previous
stage, or open `scenes/test_stage.tscn` and press F6. Save before switching
scenes if you want to return. Press F5 and choose **Esc → Load** to restore the slot.
From the project root, use Godot 4.8 to launch the
prototype, run the simulation suite or run the rendered mouse test.

```powershell
Godot_v4.8-stable_win64_console.exe --path .
Godot_v4.8-stable_win64_console.exe --headless --path . --script res://tests/test_life_sim.gd
Godot_v4.8-stable_win64_console.exe --path . --script res://tests/test_life_sim_playtest.gd
```

The evening tests assume the shipped timings. The mouse test needs a display.
Pass `-- --capture` to that test on Windows to save room and conversation
previews in the temporary folder.

## Interacting with the house

Hover over a prop to light its edges. Hold **Tab** to reveal all targets. Click one to open its wheel. Pick a spoke, click the center × or click outside to cancel. You can also hold the right mouse button over an object, drag in the direction of an action and release. A short right click leaves the wheel open. Exploration time stops while choosing.

- Use **Esc** or the upper-left menu for save, load, pause and time controls. Click the weekday for plans or the kitchen clock to pass time. Choose **Sleep** from the wall clock or **Esc → Pass time**. Use the door to reach the laundry or the lower arrow for the living room. F3 holds all the test shortcuts.
- Try the groceries beside June, the stove, fridge, window, plants and door. Ask about a running pot from the stove when June is present. Use the fridge for a snack. A busy appliance or a completed daily task can show a short status message when there are no actions left. Water each room's plants once a day. A new timer can interrupt a snack or watering. Neither action grants credit for interrupted work.
- In the laundry room, use the foreground door to get back. Try the bench, hanging plant, basket and washer. You can help June directly from the basket during a shared chore.
- See [redraw checklist and coordinates](house_art.md) for replacements. All current art added for these rooms and all copy are drafts.

## Walking through the house

Click the room name beside the clock for the floor plan. Gold marks your room and green buttons lead through an adjoining doorway. The plan pauses exploration. Click a green room to walk, or close the plan with Esc. In the painting, hovering over a door shows its destination. Click the doorway and choose the travel action. A bottom arrow points to a doorway behind you. Each crossing takes 30 game seconds, including any time that passes on the stove and washer.

* The kitchen leads to the laundry room through the painted door. The living room sits behind the kitchen camera.
* In the living room, the sofa faces the TV. Facing the sofa, the kitchen arch is on the left and the entry hall on the right. **Turn around** to face the TV. The arches swap sides. Turning is free and both cameras use the same room in the simulation.
* The entry hall faces away from the living room. On the left, the drop marks the bathroom and the flower marks June’s room. Your door has the postcard. Use the front door for the day’s plans, shifts and scheduled outings.
* Try the sofa, books, TV, record player, sink, tub, June’s window seat, your desk and your bed. These timed activities use the exploration clock and its usual interruptions. Check your desk for the day’s plans or use your bed for sleep. The calendar still starts the next morning in the kitchen.

The `rooms` entries in `life_sim/room_layout.json` give each room its title and plan rectangle in grid cells (column, row, width, height). Each view’s `exits` maps a target to a neighboring room ID. Pair every exit with the reverse route. Use `Back` for a doorway behind the camera and an outlined spot for an on-screen door. Keep both living room exit sets identical. `living_tv` is a camera angle, never a saved location.

## Getting to know June

Click June's callout on the first evening. Mention seeing June by the bakery and compare favorites. Pick a favorite and advance the last line. Sleep, then use the day menu to reach the next evening. Answer June, thank her for remembering and offer to split the pastry. Try the same route without sharing a preference.

Use **Pass time → Wait until…** to reach 19:00 or 20:30. On days off, try 13:30 too. June may choose a project, a game, a snack or a quieter activity. If she's working on the shelf or playing, answer her first, then join for ten minutes if there is time before her next plan and the pot timer. She can finish the shelf alone. Try giving her space after a rough shift, or compare giving advance notice with leaving her waiting twice.

F3 shows the latest decision, alternatives, habit, project and social history. Edit `june` in `life_sim/placeholder_household.json` for weights, timing and thresholds. Edit `life_sim/placeholder_dialogue.json` for replaceable lines, invitations, responses and callbacks. Follow the [voice guide](june_behavior_design.md#writing-the-next-exchange) and [character reference](june_character.md).

## Play through a week

The loop follows [the life sim design](life_sim_design.md). Evening choices
affect later routines and conversations. Time passes slowly while exploring
and advances by explicit costs for work, travel, chores and outings.

1. Start on Thursday evening. Click the **weekday and clock** at the top left
   to see today's plans. When June is nearby, choose **Make plans for tomorrow**
   here or from her conversation topics. **Other topics** cycles through pages.
2. Pick tea on the roof or a walk by the river. After breakfast check the
   planner again. On workdays, take an optional offscreen shift until 17:00
   or stay home. An active stove blocks leaving for work. The planner can
   also skip to 18:00 or to a scheduled outing. The original card game is
   still available separately through F3.
3. June follows her own work schedule on weekdays. On days off she may swim,
   visit the bakery or market, make lunch or work on a hobby. Check the
   planner to see what she's doing. The playtest uses Saturday and Sunday
   as days off. There is no penalty for staying home.
4. Meet June in the kitchen at 19:30. Even Sleep stops for the appointment.
   Turn off the stove by serving the soup or letting the timer expire.
   Start by 20:10 to fit the 20-minute outing before 20:30. Choose something
   to do together and head home. If you miss it, June goes alone and you can
   talk about it tomorrow. Use **Sleep anyway** to pass a waiting invitation.
5. Ask about last night at breakfast. A river photo can prompt a sketch the
   next evening. A shared tea blend comes up when June makes tea on a future
   day. One-time exchanges retire after you finish them. Chore help can
   lead to French toast, and an overcooked dinner to takeout the next night.

The household day changes at 07:00. Yesterday's summary is separate from
today's activity status. An unfinished task or clean load nobody folded
survives the transition. Sleeping repeatedly continues the calendar.

## A first evening without debug shortcuts

Start soup, take the door to the laundry room and start the washer.
Use **Pass time → Wait until…** to catch June sorting, then repeat to see her head back
to the kitchen. Follow her. As the countdown approaches a minute, ask
about work. If the timer interrupts, excuse yourself, serve the soup and
pick up the chat. Offer to keep the secret. Sleep, then check breakfast
and ask June about the stapler.

For a different evening, offer to put away groceries together. June
finishes sooner and has time to read. Check a running washer or pot by
clicking it again. Stay with it or dismiss the wheel. When a wash finishes, click
the washer to fold the towels yourself or leave them for June. If you
finish first, she can use the time for something else. You can also join
her while she's sorting, setting the table or folding. A new soup alarm
stops the shared task before it can be credited.

## Time skips, sleep and saves

- **Pass time → Wait until…** shows the next scheduled time and resolves all ties. A
  short summary shows activity changes. When
  breakfast is the only pending event this skips straight to morning.
- **Sleep** advances to the next 07:00. Waiting and sleeping stop at a new
  pot alarm. Serve in the kitchen or choose **Sleep anyway** to ignore it.
  You can also deliberately wait past the deadline. Resume play or finish the conversation before skipping.
- **Breakfast** brings both characters to the kitchen. Check the morning
  summary for leftovers or a burnt pot, towels, promises and today's meeting.
- **Save** replaces one manual slot at `user://life_sim.save` in Godot's
  project user data directory. **Load** replaces the running session on
  success. There is no autosave. Restart and F3 shortcuts leave the slot
  intact. The tests use separate process-specific slots.

For a quick test, choose **F3 → Chat before alarm**, the center arrow, then excuse
yourself. Save while the pot is ringing. Wait five minutes and load. Serve
the soup, pick up the chat, promise to keep the stapler a secret, advance the last line and sleep.
In the morning ask June about the stapler. Reload and try sleeping through
the alarm to compare outcomes.

## Conversations

F5 uses a speech bubble with a contextual wheel. The separate F6 comparison scene is an older design study.

- Click the center arrow, the unmarked part of June's line or press **Space** to advance when there is a next line. The last arrow returns to the room. The × on an opening greeting declines it.
- Let June tell the story with the arrow or Space. A highlighted word and a subject tab signal an optional follow-up. Click either to open that subject, then click the active tab again to put it away. Use **Reply** to return to a question. Direct answers appear at authored decisions. Right-drag also works on visible choices. An **!** signals that an action could touch a nerve.
- Reading and changing focus have no time cost. The mint strip below the bubble recaps the player's intent. The timer takes priority and the recap returns with a resumed conversation.
- To try the work story without a timer, choose **Bring up something else…** from June's first greeting, then **Catch up about work**. The first line shows an arrow. Click **stapler** to ask about it or let June continue. After the reveal, click **sandwich** for the lunch joke. Promise to keep it secret and advance through her thanks.

Try teasing several times, then apologize or give her space. Hurt can carry overnight. Sympathize when she talks about a frustrating shift and check in at breakfast. Encourage or discourage the unfinished shelf to influence her next decision. F3 shows the resolved subject, reaction pool and frequency of teasing. The same bubble handles alarms, resumptions, topics and outings.

1. June calls out in the room while the clock keeps running. Click her or
   her words to answer. Use **Bring up something else…** to browse other topics or the center ×
   to go back to what you were doing.
   Try telling her about a rough day and see what she asks at breakfast.
   When she sets the table with no plans pending, she can invite you to tea.
   Saying yes puts the outing on tomorrow's calendar.
2. Choose **F3 → Chat before alarm** to reset the evening and start a chat.
   Click the center arrow. Excuse yourself when the timer rings, serve the soup, then
   click June and resume. You should see the second line and follow-up choices.
   You can also keep talking instead of checking the pot.
3. After excusing yourself for the timer, serve the soup. Click June to see the return deadline. One five-minute wait leaves two minutes to return. A second
   wait expires the saved position. An unfinished topic
   can start again. Finished exchanges retire for the evening.
4. For a distant reminder, start soup shortly after 18:15, go to the laundry
   room and talk to June just before the timer rings there. Only the player
   gets the reminder. June acknowledges a timer only if she heard it.

Exploration pauses during dialogue by default. Revealing each new line costs
30 game seconds, stopping at the timer. June can linger for 90 game seconds
to finish an exchange before leaving. If she moves away, the conversation
suspends. Resume requires being together before the deadline. The F3 menu also holds exploration time.

## Try the evening

- **Leave June alone.** June's activity appears in the wheel when you click her.
  Normally she sorts clothes at 18:05 and returns at 18:08:30 to make tea
  if the stove is available. She releases it at 18:15. Pause freezes the clock,
  travel, dialogue choices and appliance controls.
- **Overlap tasks.** Start soup, use the door, start a wash and wait five minutes
  twice. June opts for lemonade if the stove is busy. Return and click Serve soup.
  Each trip costs 30 game seconds. A completed wash gives June a chance to
  fold towels at 18:35 or after a short reading break at 18:40.
- **Miss dinner.** Start soup and click Wait 30 min. The timer stops the skip
  after ten minutes. Click Wait 5 min to let the serving window expire. The pot
  overcooks once, the stove is released and a new batch can start.
- **Debug.** Use F3 for absolute time, seed, June's current choice,
  her reason, pending events, recent results and who heard the timer.
  Restart resets the evening. Restart at soup alarm resets it, starts soup
  and advances to the cue. Serve immediately or wait five minutes to compare.
  The timer banner is a visual player reminder. Only characters in the kitchen
  at the instant it rings are recorded as hearing it.

## Authoring

Edit `life_sim/placeholder_intents.json` for the live bubble. Each topic lists subject IDs in line order. A single ID can cover multiple lines. Optional `after` IDs select the subject revealed by each answer. The `answers`, `back` and `into` captions describe intentions in the same order as the corresponding authored branches. Keep decisions that change plans explicit. The player has no scripted spoken lines in this view.

Edit `life_sim/placeholder_followups.json` to choose where optional questions and reactions fit. Positions start at zero. For example, `"soup":{"lines":[1]}` lets June finish the first line and offers the basil detail on the second. Use `after` to enable a detail on June’s response to a particular answer. Omit a position to leave it quiet. A detail expires on advance. Authored choices, invitations and interruptions still come from the exchange. These timing edits are independent of the save fingerprint.

Each subject has a display name and a group. Groups supply reusable intentions. An intention appears only when the subject has a concrete caption in `prompts`. Start captions with an action verb so they also read naturally after “You”. Use `familiar` for a closer friend's response to a specific subject. Start with an existing group, then add subject-specific reactions where they improve the exchange. The resolver in `life_sim/dialogue_intents.gd` considers the subject, familiarity, fatigue and teasing history. It rotates through eligible lines in order. The save preserves the selected reaction and rotation. New consequences belong in the simulation, never the layout. Tune `tease_limit` and `cooldown_days` in the same file. Adjust `zoom` and `face_x` in `life_sim/room_layout.json` for conversation framing.

Replace temporary writing in `life_sim/placeholder_dialogue.json`. Use `calls`
for short in-room prompts and `bids` for June's opening question. The same
topic ID supplies the spoken answers in `responses`. Optional `close_calls`,
`close_bids` and `close_line` vary her tone with familiarity. Give a response
a `back` array of title/line pairs for one more turn, or an `into` topic ID
and `transition` button text to continue onto a related subject. See `intro`
for both patterns. Use `direct` to keep a question out of the topic browser.

Copy a topic
under a unique ID with a title, nonempty lines and optional responses, each
with a choice title and a final line. Omit conditions for broad topics.
Use `plan` for a June action, or `appliance`, `activity` and `room` together for
a local activity. Topics paginate. Keep up to three responses per branch.
Use `once` for completed stories, `periods` for times of day, `routine` for
a hobby rotation, `worked` for shift context, or `yesterday` and `value`
for a breakfast snapshot condition. An outing choice leaves a lasting
`outing/<choice ID>` memory. See `river_sketch` for an example.
The optional `help` entries map
June's plan IDs to joint actions and short acknowledgments. Configure pacing, invitation and
debug setup in `conversation` in the household JSON. The debug shortcut uses
the default plan timings and a two-line broad topic. A response can set a
`memory` ID. A topic can require that ID. Use `periods: ["morning"]` for
breakfast. The older `morning` boolean distinguishes daytime from evening.

Edit `life_sim/placeholder_household.json` and relaunch. All times except
`wait_minutes` are in seconds. The exploration rate is game seconds per real
second. The default rate of six gives 15 real seconds of warning before
the timer and 50 real seconds to serve while exploring. Tune the warning
with `timer_warning_seconds`, the share of remaining work with
`conversation.help_fraction`, and solo folding with `example.fold_seconds`.
Keep at most three positive wait durations and a positive travel cost.
`wake_second` sets the next day's breakfast time in seconds after midnight.
In `calendar`, Monday is weekday index zero. Period times are absolute seconds
after midnight. Keep the evening start aligned with `start_second` and the
outing window after the last short chore. `weekday` and `weekend` set default
activities. Each morning chooses a seeded routine different from the previous
one. Its `evening` map changes the activity performed in an existing time slot.
The `rooms` map locates June, defaulting to the kitchen. Update the placeholder
invitation lines if you change the meeting time. The two outing views and
apartment are drawn in `placeholder_room.gd`.
Use the `breakfast_*` labels for the summary associated with each dinner outcome.
`activities.soup` sets simmer duration, serving window and outcomes.
`wash_towels` draws a result from its outcome list using the local seed.
Keep kitchen, laundry, player, June and activity IDs stable for this scene.

June considers `june_plans` in array order at startup and after each timed
commitment. Each opportunity can start once, from `from_second` inclusive to
`until_second` exclusive relative to the start. A busy `appliance` or unmet
`requires_finished` skips that candidate. The first eligible plan wins.
To add a choice, copy a timed entry above its fallback, give it a unique ID,
a room and a positive duration, then add its label. Leave the open-ended
rest entry last. Keep optional prop names in `props` and text in `labels`.

`life_sim/placeholder_room.gd` draws the temporary scenery and props.
`life_sim/household_example.gd` owns UI, hit areas and the live
`scenes/idle_character.tscn` instance. Adjust its placement using
the per-room `seat` values in `life_sim/room_layout.json`. The earlier example camera keys in the household configuration are unused and kept for save compatibility. June uses the existing seated pose
throughout. The activity labels and props stand in for action-specific poses.

## Simulation contract

- Use one `Simulation.new(Simulation.load_settings())` per run. Call
  `explore(delta)` or `advance(seconds)`. Both honor `world.paused` and
  process through the target second. Read `world.locations`, `world.activities`,
  `world.in_use`, `world.history` and `pending_events()`.
- Use a unique request ID outside the reserved `plan/` prefix for each
  `schedule_move(id, actor, room, at)` or `start_activity(id, actor, kind)`.
  Activity completion and expiry precede moves, then June chooses a plan.
  Submission order breaks remaining ties. The timer observes the room before
  same-second arrivals. `serve(id, actor)` requires the initiating actor in the
  kitchen before the exclusive deadline. Read `task.heard_by` for later reactions.
- Use `skip_to(target)` for player waits and `sleep_until_morning()` for
  bedtime. Breakfast is processed after other events at the same second.
- `life_sim/save_slot.gd` stores versioned plain values including fractional
  time, RNG state, queue order, action IDs, ongoing activities, plan progress,
  timer witnesses, chat position, memories and the breakfast snapshot.
  The save is written to a temporary file before replacing the slot.
  The loader checks the version and all three JSON data sets before replacing
  the session. Editing any data set can invalidate older saves. Start a
  fresh playtest after content edits. Version 7 also saves June's choices,
  project, habits, preferences, approaches, reaction state, intent recap and follow-up position. Versions 1–6
  cannot be loaded. There is no migration or automatic overwrite.

## Acceptance coverage

The headless suite checks free evenings, concurrent tasks, nearby and distant
alarms, prompt and late returns, one-time expiry, event ordering, breakfast,
save continuity and replay. It compares full evenings under three seeds using
short steps and long skips. The rendered suite uses mouse input, checks live
exploration and dialogue pause, then controls game time through the buttons.
It covers a regular evening through breakfast, a shared chore and solo laundry,
ignoring a timer, save/load while interrupted, and the original stage switch.
Recurring checks compare 15 mornings advanced by sleep and individual events,
verify weekends, kept and missed plans, saved outings and laundry in progress.
The rendered mouse test plays Thursday through Monday, including both outings.
