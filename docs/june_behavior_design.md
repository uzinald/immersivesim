# June • Behavior design

Read [June's character reference](june_character.md) for the reasons behind her behavior and [the life sim design](life_sim_design.md) for the wider game. This is a design foundation. The [playtest guide](life_sim_foundation.md) describes what actually runs today.

## Decision order for development

The creator ranked these priorities in this order. Use them to resolve tradeoffs.

1. Keep June recognizable across situations.
2. Make ordinary decisions believable.
3. Give the player varied interactions worth replaying.
4. Give appetite, food and weight-related behavior depth.
5. Make June's life outside the player apparent.
6. Let connected systems produce unexpected situations.

Emotional depth, growth, companionship, romance, humor and meaningful consequences still matter. A quiet evening that makes sense is a good outcome.

## What to build on

| Existing foundation | Next useful extension |
|---|---|
| [Daily cycle](../life_sim/daily_cycle.gd) and [simulation](../life_sim/simulation.gd) | Preserve the clock, schedule windows, urgent stops and appliance reservations. Allow more than one sensible use of a free window. |
| [Household data](../life_sim/placeholder_household.json) | Author a few competing opportunities and reasons to favor them. Keep tuning beside the content. |
| [Conversation](../life_sim/conversation.gd) and [placeholder writing](../life_sim/placeholder_dialogue.json) | Select a relevant topic, a gesture, an invitation or silence based on what she knows and whether the player is available. |
| [World state](../life_sim/world_state.gd) and [save slot](../life_sim/save_slot.gd) | Persist facts that affect future choices, including commitments, player preferences she has learned and any unfinished work. |
| F3 diagnostics and [playtests](../tests/test_life_sim_playtest.gd) | Explain the decision to developers. Let players recognize patterns through repeat encounters. |

[June's prototype decisions](../life_sim/june_personality.gd) run at free periods between commitments. The shelf, snack habit, recent meals, a rough workday, learned preferences and missed plans carry different consequences. Shared days unlock a more comfortable voice. These are playtest defaults, with no romance progression or physical weight model.

### Writing the next exchange

June and the player recognize each other from work. They've barely spoken. Let her start with something easy to answer, like what to get at the bakery. Later, let her remember the answer without making a speech about it.

Aim for a young adult voice with the timing of a slice-of-life anime. When comfortable she can tease first, let something sincere slip and get flustered when the other person catches it. Give her room to be straightforward too. Read each line aloud. Cut explanations of feelings the player can already see, stock comebacks and jokes that assume a shared history the game hasn't earned.

In the placeholder dialogue, keep `close_lines` aligned with `lines` and use `close_line` on individual replies. Keep the same choice and consequence across voice variants. Test both levels of familiarity and an interrupted exchange.

## How to decide what June does

Use this sequence when implementing a concrete choice. Keep deterministic obligations separate from discretionary decisions.

1. **Find the opportunity.** Reconsider after finishing something, reaching a commitment, receiving a suggestion, noticing a cue or encountering a blocked plan. Reuse the current choice while it still makes sense.
2. **Check what she can do and know.** Is she there, free, informed and willing? Is the resource available? Is there time before the next commitment? An event in world history is evidence for June only if she witnessed it, learned about it or can see a consequence.
3. **Protect commitments and boundaries.** Honor hard deadlines and explicit decisions. A genuine refusal removes that option. A blocked plan can wait, change or expire. An accepted promise has more weight than a casual thought.
4. **Compare a few valid alternatives.** Start from stable likes and dislikes. Consider current needs, mood, an unfinished task, recent repetition and who is available. A tempting short-term choice can occasionally beat a long-term intention when there is a concrete reason.
5. **Use seeded variation among plausible options.** Make a draw when deciding, not each frame. Save the result and next reconsideration point. Critical story beats and boundaries stay authored. Same state, seed and inputs should reproduce the decision.
6. **Act and recheck.** Reserve shared resources, allow urgent interruptions, and verify the conditions at completion before applying each effect once. A failed attempt doesn't earn completion credit.
7. **Show one readable cue.** A prop, an offer, where she sits or a short remark can be enough. In F3, expose the reason, relevant observation, skipped alternative and next decision time. Keep exact internal reasoning out of normal play.

### One ordinary evening, several outcomes

June has time before dinner. A plant needs attention, a clean wash is waiting and the player is in the kitchen.

| What changes | Plausible choice | What the player sees |
|---|---|---|
| She promised to help with the wash | Honor the promise while the load is available | She heads to the laundry room and starts folding |
| The player already folded it | Use the time for her plant | The pot and supplies appear by the window |
| The player offers help with her unfinished shelf | Brief defensiveness, then a chance to work together | She keeps ownership of the project and can give the player one part |
| The player is occupied | Continue independently, let the topic wait | No interruption just to announce a routine change |
| A timer rings nearby | Acknowledge it if appropriate and offer a break | The conversation can be resumed |
| It rings elsewhere | Continue unless told or another cue reaches her | The player's private reminder supplies no knowledge to June |

The plant and shelf are proposed examples. A low-cost first project could store one project ID, a step and the next opportunity. A single advance during an unattended period can make her independence visible. Defer a general project system or simulation of offscreen relationships until a playable situation needs it.

## Attention, influence and relationships

- June usually approaches for a reason. Attachment can increase how often she looks for opportunities. Vary quieter days and sociable ones. Respect the player's current activity. Casual topics can wait for a break. An important matter can interrupt.
- A player can suggest, invite, make something available or negotiate who does what. June can accept, decline, defer or counteroffer. An offer to take over a project can feel very different from offering to help with it.
- Familiarity improves the player's ability to read recurring cues. A small change in where she sits, a more candid remark or a familiar joke can gradually communicate more. Broad descriptions are appropriate where useful. Don't reveal private feelings as exact meters.
- Friendship can be emotionally rich and complete. June may develop feelings independently and initiate small affectionate moments. Major relationship changes need player participation. Don't infer romantic consent from closeness, embarrassment or dependence.
- A missed evening can disappoint her. A cancellation with notice, a no-show and repeated broken promises have different meanings. She has to know the difference. A genuine repair can matter without erasing a pattern.

## Memory without a writing explosion

**Keep the fact small and give it a job.** Most memories can change a decision without requiring a new line. For any proposed fact, identify how June learns it, which future decision reads it and when it should stop mattering.

| Priority | Example | Useful effect | Lifetime |
|---|---|---|---|
| Essential | Authored milestone, revealed confidence | Unlock a specific follow-up or prevent repeating a story | Until resolved or permanent if the story needs it |
| Essential | Agreed outing, time window, kept or missed | She waits, goes alone or offers a later conversation | Active until resolved, then retain only the consequence needed |
| Important | Player states a favorite pastry | She considers it on a later shopping trip | Until corrected |
| Important | Repeatedly observed chore preference | Change what she offers in a negotiation | Tentative and reversible. One isolated choice is weak evidence |
| Optional | Shared river photo | She chooses sketching, then offers one drawing topic | Keep the hook until used, then retire it |
| Usually transient | An ordinary snack or passing irritation | Affect the next immediate choice if relevant | Drop when the situation passes |

**A small callback budget is viable.** The existing photo → sketch is a model. Reuse the outing choice, a familiar prop and a single optional exchange. The player who misses the drawing can still notice the sketchbook. An author doesn't need separate writing for every day, mood, outfit, meal and relationship combination.

For a new shared experience, first try one visible consequence with no dialogue. Add an authored line only if it conveys something the action can't. Offer at most one competing callback at a time as a starting playtest rule. Defer the others, allow silence and retire spent anecdotes. Avoid a permanent transcript of trivial events or a universal private-joke generator.

## Food, habits and appearance

Keep physical state, desire, intention and interpretation distinct. June can be full, want a favorite pastry, intend to save it, then find the thought behind the gift particularly compelling. She can also genuinely decline. A gift is an opportunity, never a guaranteed outcome.

- Play enjoyment, taste, comfortable fullness and difficulty stopping as primary motives. Boredom, stress relief and putting something off can matter in context. Her favorite categories are pastries, savory comfort food and takeout.
- Let a familiar context start to favor a repeated choice. If the context changes or she makes a different choice repeatedly, let that tendency weaken. One evening should not rewrite her character.
- She may underestimate her intake, treat a repeated indulgence as exceptional, minimize changes or make a short-lived effort to change. Trust may reduce concealment. Confidence and indulgence can grow together.
- Player influence is indirect and gradual. June makes her own choices even without the player. Keep her preferences, confidence and appetite independent of the rig's visual weight stages. Defer exact rates and thresholds to dedicated design and testing.

## Character checks for a scene or playtest

These seven cases reflect the creator's corrections in round 9. They're tendencies, not mandatory sequences.

| Situation | Recognizable response | Avoid assuming |
|---|---|---|
| Comes home with too many purchases | Proudly shows them off, explains the savings if challenged, possibly mentions a gift | Immediate shame or concealment |
| Receives a sincere outfit compliment | Looks away, thanks them awkwardly and plays down the effort | Fishing for more praise |
| Offered a takeover of an unfinished project | Defensiveness, then openness to collaboration | Gratitude for having control taken away |
| Offered a thoughtful favorite dessert | The gesture and temptation can win even when quite full | A fixed yes or no based on one need |
| An evening is cancelled | Visible disappointment despite saying it's fine. Repetition hurts more | Automatic retaliation or demands for compensation |
| Given space after saying she's fine | Private disappointment, possible later pretext or message | The player should have ignored her answer |
| Makes two portions out of habit while alone | Rationalizes, feels lonely, may ask when they'll return | An immediate romantic revelation |

For implementation checks, compare the same scene with June present and absent, one incident and a repeated pattern, an available and blocked resource, and early friendship and deep trust. Try ignoring the invitation. Compare a large skip with smaller steps and save/load across a pending decision. Check for duplicate effects, impossible knowledge and repetitive dialogue. Use the [launch and test guide](life_sim_foundation.md).
