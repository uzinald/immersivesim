# Card minigame

## Current rules (these replace anything older below)

- **Departments:** nine, and a card can have two. Each day uses five (`active_departments`). Bonuses and
  their thresholds are in `config.json` under `bonuses`. They count desks filled (a size 3 minion is 3);
  copies of one minion count once.
- **Card pool:** 67 minions. Each department has one Legendary of its own. The full list is on the
  Departments tab of the card spreadsheet.
- **Playstyles:** Executive (Credit, Promote), Records (Forms), Break Room (Snacks), IT (Jam, Fix),
  Scheduling (Meetings, Haste), HR (Burnout, Handover), Marketing (Buzz), Sales (money held, Hiring
  Bonuses), Night Shift (Overtime, Deadline).
- **Loop limits:** Haste from a card only fires on its own swing, never on an extra attack. A minion
  takes at most 40 extra attacks and 40 Buzz atk per fight (`MAX_EXTRA_ATTACKS`, `MAX_BUZZ`).
- **Icons:** `art/ui/star.png` and `art/ui/equip.png` are placeholders; replace the files to redraw them.
- **Levels:** two copies make a two star, two of those a three star. See `CardDB._level_up`. There are no Triplets.
- **Desks:** `desks_by_hour`, 5 rising to 8.
- **Performance reviews:** hours 4 and 7.
- **Legendaries:** none before hour 5.
- **Selling:** the next hire at that desk inherits half the day atk the seller gained.

A card auto-battler played during work blocks. Minions attack an office assignment whose effort is the round's quota; it never attacks back. Damage is the raw fight total. Day points account for the assignment quota and final objective. Open the game with **Playtest Card Game** on the test stage.

**Cards live in `docs/work_card_game_card_library.xlsx`** (stats, text, costs). This doc has only rules and code notes. After editing the sheet, copy the change into `minigame/data/*.json`.

## Day flow

1. Five of the eight departments are hiring today, plus neutral cards. Pick a starting crew.
2. Eight hours, eight fights. Each hour: any interruption, any memo, then **pick one of three doors**, shop, arrange and fight.
3. Every day has two random interruptions (from `interrupts` in `run_state.gd`), a company memo before hours 3 and 6, the Rival in hour 4, lunch before hour 5 and the final audit in hour 8 (Early or Late, chosen when you leave the shop).
4. Doors are a special shop, an event and a wildcard. Shops: department (3 of 4 hires), Executive Recruiter (luxury odds, from hour 3), discount, free reroll, cash. Events do not repeat within a day.
5. Lunch pays money, gives the Rival upgrade if earned, one pivot (Transfer, Specialize, Reorganize) and Vendor Visit or Potluck.

Shops have 4 hires, a policy and a consumable. A general shop guarantees one hire from the department you own most of. Rarity odds rise by hour (`hour_odds` in `config.json`). Tripling a card earns a pick of a rarer one.

Door, event, memo and interruption names and text live in `events.json`; their rules are in `run_state.gd`.

Consumables are marked **Equip** (stays on one card until it is sold) or **One use**. Echo, from a card or Meeting Agenda, also doubles Handover.

**After any card change run `python tools/sync_card_sheet.py`** so the card library spreadsheet matches the build. The set is capped at 120 (minions, policies and consumables; Tripled forms don't count).

## Board and cards

| Area | Capacity | Rules |
| --- | --- | --- |
| Board | 8 slots | Minions fill 1 to 3 connected slots. Order matters |
| Reserves | 10 slots | Filled by card size. Inactive, except Remote |
| Pocket | 3 consumables | Held until used |
| Policy slots | 2 | Active in every fight while slotted |

- Cards are **minions**, **policies** or **consumables**. Policies stay active until swapped out.
- Minions have a size, tribe (or none), rarity (C common, R rare, E epic, L legendary), attack (atk) and swing timer.
- Moving cards, changing policies and using consumables happen only between rounds.
- **Neighbors** are the minions directly touching a card’s left and right sides. An empty slot is not a neighbor.

## Fight rules

- A fight lasts 30 seconds and always runs to the end, in deterministic 0.05s ticks.
- Each minion's timer counts from 0; at its swing time it attacks and restarts. **The general minimum is 0.25s.** Last One in the Office has 5 atk, an 8s base timer and a 1s personal minimum after all timer modifiers.
- Minions ready on the same tick attack from left to right.
- A card's effect happens when it attacks, unless it is an always-on rule or a keyword says otherwise. A 0 atk attack still counts.
- **To resolve an attack:** check Jam, check Eat, total atk, add it to progress, resolve effects, then count it toward Burnout and Promote.
- Atk is base atk plus Forms and buffs, minus penalties. It cannot go below 0.
- **Extra attacks** (Credit, Fix, attack again) don't reset the timer. Each card can give a minion one per natural attack of the chain's first minion (two with Echo or "twice"), and a chain stops at 8 links.
- Changes to minions last for the fight unless the text says "for the day".
- Random choices use the run's seeded random number generator.

## Keywords

| Keyword | Rule |
| --- | --- |
| **Haste (Ns)** | Cuts N seconds off the current swing. At 0 or less, the target attacks on the next tick |
| **Jam (N)** | The target loses its next N attacks, including their effects. The timer still restarts |
| **Fix** | Removes all Jam, then the target attacks immediately. Does nothing to unjammed minions |
| **Meeting (Ns)** | The target's timer pauses for N seconds. Its next attack gets +5 atk per second spent. Meetings add together |
| **Forms (N)** | Gives N Forms, each +1 atk. Maximum 40 per minion |
| **Snack (N)** | Adds N to your shared Snacks, which reset each fight |
| **Eat (N)** | When attacking, spends N Snacks for the listed bonus, if you have them |
| **Credit** | The target attacks again. Attack growth on receiving Credit triggers once per recipient per simulation tick. Per My Last Email sends Credit only on a natural swing and skips other Emails |
| **Sync** | Triggers when another minion's natural swing lands on the same tick. It does not multiply damage; a card may state a separate bonus such as extra Promote steps |
| **Echo** | The card's effect happens twice. Its atk scores once |
| **Buzz** | Gains +1 atk for the fight each time any other keyword triggers |
| **Burnout (N)** | Leaves after N attacks and returns next round. Its slots count as empty |
| **Promote (N)** | After N attacks in a day, gains the listed bonus for the day. Happens once. A synced swing can count for multiple Promote steps when its ability says so |
| **Onboarding (Ns)** | No attacks for the first N seconds. Its swing timer starts after that |
| **Deadline (Ns)** | The listed bonus is active in the last N seconds |
| **Overtime (Ns)** | Keeps attacking for N seconds after the fight ends |
| **Remote** | The effect works only from reserves. Its timer runs there, but its atk doesn't score |
| **Handover** | The listed effect happens when you sell it |
| **Hiring Bonus** | The listed effect happens whenever you obtain it, whether bought or received free (starting bundle, event hire, Recruiter or Headhunter) |
| **Gossip** | At fight start, copies the left neighbor's keywords, with their numbers and bonuses |
| **Triplets** | When you own 3 copies, they merge into one Tripled card |

### Leftovers effects

Each is equally likely and applies to the eater for the fight. The first four are the "good" ones.

| Effect | Result |
| --- | --- |
| Best Thing Ever | Its atk is doubled |
| Sugar Rush | Its swing timer is halved |
| Sharing Is Caring | Its neighbors gain +3 atk |
| Second Helping | Attacks again after each natural attack |
| Food Coma | Jam (2) |
| Questionable Smell | Its neighbors lose 2 atk |
| Indigestion | Its swing timer is 2s longer |
| Run to the Restroom | Moves to the far right of the board and gets Meeting (5s) |

## Consumables

Used between rounds. ⏱ lasts one fight, 📅 the rest of the day, ⚡ is instant. 📌 attaches to one minion for the rest of the day, including in reserves; each minion holds one, a new one replaces it, and selling the minion destroys it.

## Work blocks and scoring

The calendar is generated before hiring. Shopping decisions cannot change it. Hours 1, 5 and 8 use normal shifts. Base quotas are in `config.json`. Hour 4 has the Rival. Hours 2, 3, 6 and 7 draw four different assignments from Rush (20s), late shift (40s) and three client conditions (half damage on the edges or centre, or a 6s briefing). See `config.json` for pay and quota factors.

| Hour | 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 | Total |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Rank 1 base | 150 | 240 | 340 | 430 | 520 | 620 | 720 | 830 | 3,850 |

- Multiply by 1 + 0.35 × (rank − 1) for higher ranks. Each hour scores damage × base quota / assignment quota, rounded. Payday uses the actual assignment quota. The rating uses the sum of the base quotas.
- The final hour awards 15% of its base quota in bonus day points if the chosen window contains enough of the fight's total damage. Early needs 35% in the first 10s. Late needs 45% in the last 10s and includes Overtime swings. Zero damage earns no bonus.
- Rating thresholds are D below quota, C at 100%, B at 125%, A at 150% and S at 200%.

## Money, supply and hiring

- Start with $10. Each of the first seven reports pays $5 plus $1 per complete 20% over the goal (maximum $3 extra), applicable shift pay and day bonuses. Performance Bonus gives $2 at 150%, up to three times a day. Lunch adds $5. The final report pays in points.
- Choose a general shop by one visible hire and a commercial perk. Each shop rolls three distinct hires, one policy and one consumable, from the full eligible pool. Common, rare, epic and legendary hires cost $3, $5, $8 and $12 before discounts. All rarities are available at rank 1.
- Each card starts with three copies. Starters, purchases, events, copies and free hires all draw from the same supply. Viewing an offer, pinning or rerolling spends no copy. Selling a minion or returning a policy restores that card. Selling a Tripled minion returns all three. Consumed items stay spent. Stock changes apply to future offers.
- Regular cards are weighted by rarity × remaining copies. A Triplets card keeps its full three-copy weight while any copies remain. The third copy merges automatically. Exhausted cards are ineligible.
- Pin one unsold offer across rerolls into the next shop. The offer occupies one of the normal slots. Hires and extras reroll separately, starting at $1 and rising $1 each time per section until the next shop. Resale normally pays half the base cost, rounded up.
- Change Request moves an attachment between two teammates. Any displaced attachment goes into the drawer slot freed by the request.

## Code

| Part | File |
|---|---|
| Cards, policies, consumables, numbers | `minigame/data/*.json` |
| Fight simulation (no nodes) | `minigame/sim/fight_sim.gd` |
| Starting pairs, budgets and trial fights | `minigame/run/starter_bundles.gd` |
| Day flow, shop, money, card moving | `minigame/run/run_state.gd` |
| Screen, shop, input and fight playback | `minigame/ui/card_game.gd` |
| Card drawing and card motion (hover, lunge, flip, shake) | `minigame/ui/card_view.gd` |
| Keyword bolding and number colours | `minigame/ui/card_text.gd` |
| The assignment being attacked (names in `data/enemies.json`) | `minigame/ui/enemy_view.gd` |
| Projectiles, Credit lines, numbers, particles | `minigame/ui/fx_layer.gd` |
| Damage meter, day timeline | `minigame/ui/meter.gd`, `timeline.gd` |
| Sheen, burnout and background | `minigame/ui/*.gdshader` |

Card art goes in `art/cards/size<1|2|3>/<card id>.png` (500x900 per slot); it is picked up
automatically. All cards use the common size 1 frame, stretched for sizes 2 and 3.

Changing a number only needs the JSON (use the existing ids; art is matched by id). A new kind of effect needs a case in `fight_sim.gd`.

Tests: `tests/test_card_sim.gd` and `tests/test_card_run.gd` run headless (the sim test takes about
a minute). `tests/test_card_game.gd` needs a rendering device; add `-- <folder>` for screenshots.

## Screen

Reserves run along the bottom, the board sits above them and the shop or assignment is on top.
Card views persist in their own layer and are tweened to their places; everything else is rebuilt
by `refresh()`. The simulation adds visual-only events (`fx`) and records which card each Credited
attack came from (`sources`); `FightSim.preview()` gives the numbers and Credit links shown before a fight.

## How the code reads unclear cards

- **Big Boss:** Credit aimed at anyone else goes to him, so he attacks again and grows.
- **Buzz:** counts once per keyword use, not per target, from any card including itself. Passive keywords (Remote, Deadline, Overtime) don't count by themselves.
- **Echo:** repeats effects and Eat rewards; Snacks are spent once.
- **Tripled:** merging keeps the copies' day bonuses; no extra room is needed for the third copy.
- **Hungry Hannah:** Snacks eaten count toward her every 8 across the fight.
- **Performance Improvement Plan:** +10 atk and Burnout (8) for the rest of the day. **Team-Building Retreat** also lasts the day.
- **Mystery Leftovers:** the eater spends no Snacks, gets its Eat bonus and one random Leftovers effect (good or bad).
- **Onboarding:** the swing timer starts when Onboarding ends.
- **Burned-out, sitting-out and Volunteer slots** count as empty and are not neighbors.
- **Overtime:** only the Overtime minion acts after the buzzer.
- **Handover:** Two Weeks’ Notice passes +4 plus day atk bonuses, with an extra +4 after burning out at least once that day.

### Sync and Three-Month Temp

A synced natural swing is still one attack for damage. Three-Month Temp's Sync rule advances its Promote counter by 3 for that swing; it does **not** deal its base atk three times. Combat playback calls this out with a TRIPLE! banner and three separate +1 PROMOTE pips, while the actual damage number remains one hit.
