# Card minigame

A card auto-battler played during work blocks. Minions attack an office assignment whose effort is the round's quota; it never attacks back. "Score" and "progress" both mean damage. All numbers are untested placeholders. Open the game with **Playtest Card Game** on the test stage.

**Cards live in `work_card_game_card_library.xlsx`** (stats, text, costs). This doc has only rules and code notes. After editing the sheet, copy the change into `minigame/data/*.json`.

## Day flow

1. **Binder:** before work, pick cards from your permanent collection. Minimum 30; use the whole collection if it is smaller.
2. **Starting bundle:** choose 1 of 3 random bundles and get 1 consumable from the binder. Each bundle targets a similar combined size/rarity power; its budget uses visible card size and rarity, not simulated battle results.
3. **Shop 1.**
4. **Rounds 1 to 3:** shop, prep, fight, payday.
5. **Lunch:** bonus money before the fourth round's shop.
6. **Rounds 4 to 6:** shop, prep, fight, payday.
7. **Result:** total progress sets the day’s rating.

There is no hand or card drawing. Fights are automatic. Board, reserves, money, attachments and day buffs reset at the end of the day.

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
- Each minion's timer counts from 0; at its swing time it attacks and restarts. **A swing timer can never go below 0.25s.**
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
| **Credit** | The target attacks again |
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

## Calendar

Each shop offers three invites, each a department to hire from plus a work block; one is always General and Normal. Each day rolls 2 or 3 break-event stops at different points between rounds 2 and 6, so rewards do not land on a fixed every-other-round schedule. Events include job interviews, training, cross-training, Lost and Found, or an expense report. Block numbers are in `config.json` (`blocks`). Departments are worked out from a card's abilities (`run_state.gd`).

| Block | Effect |
| --- | --- |
| Rush job | 20s fight, 60% quota, +$3 if met. The shorter fight lowers the day score |
| Clients | Edge desks or middle desks deal half, or no attacks for 6s; lower quota, +$5 |
| Late-night shift | 10 extra seconds, 125% quota, +$7 if met |
| Rival team | 160% quota, +$6. It is a score target, not a second board |

## Quotas and rating

| Round | 1 | 2 | 3 | 4 | 5 | 6 | Total |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Rank 1 quota | 150 | 240 | 340 | 430 | 520 | 620 | 2300 |

- For higher ranks, multiply by 1 + 0.35 × (rank − 1).
- Day score is all progress from all six rounds. As a share of total quota: below 100% is D, 100% is C, 125% is B, 150% is A, 200% is S.
- Missing a quota has no penalty beyond lost bonus money. The rating decides pay and promotion progress outside the minigame.

## Money and shop

- Start with $10. After each round gain $4, plus $1 for each full 20% over quota, up to $4 extra. Lunch adds $5.
- A shop comes before every round. It offers 3 minions, plus 1 policy and 1 consumable, from your binder. Higher ranks unlock higher rarities.
- Minions cost $3 common, $5 rare, $8 epic and $12 legendary. Policies and consumables use their listed cost.
- Shop views are keyed by card identity so rerolls and changed paths cannot leave a stale face attached to a Buy button.
- The minions and the policy/consumable pair are rerolled separately. A reroll costs $1, and each one raises that section's price by $1 until the next shop. Selling returns half the price, rounded up; a Tripled card returns half of three copies.

## Code

| Part | File |
|---|---|
| Cards, policies, consumables, numbers | `minigame/data/*.json` |
| Fight simulation (no nodes) | `minigame/sim/fight_sim.gd` |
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
- **Mystery Leftovers:** the eater spends no Snacks, gets its Eat bonus and one random good effect.
- **Onboarding:** the swing timer starts when Onboarding ends.
- **Burned-out, sitting-out and Volunteer slots** count as empty and are not neighbors.
- **Overtime:** only the Overtime minion acts after the buzzer.
- **Shop:** reroll prices reset at every shop. Policies are only owned while slotted. All rarities are available at rank 1 (`rarity_min_rank`).

### Sync and Three-Month Temp

A synced natural swing is still one attack for damage. Three-Month Temp's Sync rule advances its Promote counter by 3 for that swing; it does **not** deal its base atk three times. Combat playback calls this out with a TRIPLE! banner and three separate +1 PROMOTE pips, while the actual damage number remains one hit.
