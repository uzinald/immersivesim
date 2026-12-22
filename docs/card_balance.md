# Card balance tool

Estimates card power from bot players using the game's own shop and fight code.

```
godot --headless --path . --script res://tools/balance/balance_sim.gd -- --days=120 --pairs=8
python tools/balance/report.py          (needs openpyxl)
```

The result is `balance_runs/balance_report.xlsx`. A run takes about an hour on one core. It resumes if stopped. **Delete `balance_runs/` after changing any card or rule**, or old results are reused. More `--pairs` means less noise.

## What is measured

| Measure | How | Catches |
| --- | --- | --- |
| Board | Card added to 40 bot-built boards, compared with a plain body of the same size | Direct and support value, ceiling, partners |
| Day | Card handed over free at the start of a day, compared with the same day given the plain body | Money, growth, Handover |
| Bot pick rate | Bought / offered | Only how the bots judge it |

Power = 0.5 Day + 0.35 Board average + 0.15 ceiling (z-scores, weights editable in the report). Balance on **vs same rarity**.

## Workflow

1. Run, then sort by "vs same rarity".
2. Act first on cards where Board and Day agree and Day isn't marked noisy.
3. "Situational" cards: check whether their partners are realistic to assemble before buffing.
4. Change one batch of numbers, delete `balance_runs/`, run again.

## Limits

- Bots are not people. The "sharp" bot does no better than "average", so hard-to-find combos and positioning are undervalued.
- Bots rarely save money, so they almost never buy Legendaries (Day still tests them, handed over free).
- Each card gets only 8 day pairs by default, and one pick can change a whole day.
- Policies and consumables are compared with nothing, and their day values are especially rough.
