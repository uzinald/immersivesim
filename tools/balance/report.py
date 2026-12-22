"""Turns balance_runs/results.jsonl into balance_report.xlsx.  python tools/balance/report.py [run dir]"""
import json, math, pathlib, statistics as st, sys
from openpyxl import Workbook
from openpyxl.styles import Font, PatternFill, Alignment, Border, Side
from openpyxl.formatting.rule import CellIsRule

ROOT = pathlib.Path(__file__).resolve().parents[2]
run_dir = pathlib.Path(sys.argv[1]) if len(sys.argv) > 1 else ROOT / "balance_runs"
done = {}
for line in (run_dir / "results.jsonl").read_text(encoding="utf-8").splitlines():
    try:
        row = json.loads(line)
        done[row["key"]] = row
    except json.JSONDecodeError:
        pass  # a line cut off by stopping the run

def data(name):
    return {e["id"]: e for e in json.loads((ROOT / f"minigame/data/{name}.json").read_text(encoding="utf-8"))}

cards, policies, consumables = data("cards"), data("policies"), data("consumables")
config = json.loads((ROOT / "minigame/data/config.json").read_text(encoding="utf-8"))
quotas, total_quota = config["quotas"], sum(config["quotas"])
base = [v for k, v in done.items() if k.startswith("base:")]
names = {k: v["name"] for k, v in cards.items()}

def mean(x):
    return st.mean(x) if x else None

def day_value(card_id, against):
    """Typical change in day score from being handed the card, and its standard error.

    Scores are heavy-tailed (one runaway combo can be 4x a normal day), so each pair is a ratio, and
    the best and worst pair are dropped. Values are logs until the report turns them into percent."""
    diffs = []
    for key, row in done.items():
        parts = key.split(":")
        if parts[0] == "grant" and parts[1] == card_id:
            other = done.get(f"grant:{against}:{parts[2]}" if against else f"base:{parts[2]}")
            if other:
                diffs.append(math.log((row["score"] + 1) / (other["score"] + 1)))
    if len(diffs) < 4:
        return None, None, len(diffs)
    kept = sorted(diffs)[1:-1]
    return mean(kept), max(st.stdev(kept), 0.02) / len(kept) ** 0.5, len(diffs)

def percent(log_ratio):
    return None if log_ratio is None else math.exp(log_ratio) - 1

def board_values(card_id):
    rows = done.get("lab:" + card_id, {}).get("rows", [])
    return [max(-4.0, min(4.0, r[0])) for r in rows], rows

def partners(rows):
    """Cards whose presence on a test board most raises this card's value. Rough: small samples."""
    overall = mean([r[0] for r in rows]) or 0
    seen = {}
    for value, here in rows:
        for other in set(here):
            seen.setdefault(other, []).append(value)
    lifts = sorted(((mean(v) - overall, k) for k, v in seen.items() if len(v) >= 4), reverse=True)
    return ", ".join(names.get(k, k) for lift, k in lifts[:3] if lift > 0.05)

def pick_rate(card_id):
    offered = sum(d["offered"].get(card_id, 0) for d in base)
    bought = sum(d["bought"].get(card_id, 0) for d in base)
    return min(bought / offered, 1) if offered else None

def shrink(rows, key, se_key):
    """Pulls noisy day values toward the average, more the noisier they are."""
    have = [r for r in rows if r[key] is not None]
    if len(have) < 3:
        return
    centre = mean([r[key] for r in have])
    true_var = max(st.variance([r[key] for r in have]) - mean([r[se_key] ** 2 for r in have]), 1e-4)
    for r in have:
        r["shrunk"] = centre + (r[key] - centre) * true_var / (true_var + r[se_key] ** 2)

def collect(items, kind):
    out = []
    for card_id, card in items.items():
        values, rows = board_values(card_id)
        against = f"_filler{card['size']}" if kind == "minion" else ""
        day, se, n = day_value(card_id, against)
        ordered = sorted(values)
        out.append({"id": card_id, "card": card, "day": day, "se": se, "shrunk": day, "n": n,
                    "median": st.median(values) if values else None, "mean": mean(values),
                    "p90": ordered[int(0.9 * (len(ordered) - 1))] if values else None,
                    "helps": mean([v > 0 for v in values]) if values else None,
                    "tripled": mean(done.get("lab:" + card_id, {}).get("tripled", [])),
                    "pick": pick_rate(card_id), "partners": partners(rows) if values else ""})
    shrink(out, "day", "se")
    return out

wb = Workbook()
bold, head_fill = Font(name="Arial", bold=True, color="FFFFFF"), PatternFill("solid", fgColor="30343F")

def table(ws, headers, rows, widths, formats, start=1):
    for c, text in enumerate(headers, 1):
        cell = ws.cell(start, c, text)
        cell.font, cell.fill = bold, head_fill
        cell.alignment = Alignment(wrap_text=True, vertical="center")
    for r, row in enumerate(rows, start + 1):
        for c, value in enumerate(row, 1):
            cell = ws.cell(r, c, value)
            cell.font = Font(name="Arial")
            if c - 1 in formats:
                cell.number_format = formats[c - 1]
    for c, width in enumerate(widths):
        ws.column_dimensions[ws.cell(start, c + 1).column_letter].width = width

PCT = "+0%;-0%;0%"
ws = wb.active
ws.title = "Minions"
settings = wb.create_sheet("Weights")
table(settings, ["Part of Power", "Weight"],
      [["Day value (paired full days)", 0.5], ["Board value (average)", 0.35], ["Ceiling (best boards)", 0.15],
       ["Strong / Weak threshold", 1.0]], [34, 10], {})
for r in range(2, 6):
    settings.cell(r, 2).font = Font(name="Arial", color="0000FF")

minions = collect(cards, "minion")
last = len(minions) + 1

def z(col, r):
    rng = f"{col}$2:{col}${last}"
    return f"IF(ISNUMBER({col}{r}),({col}{r}-AVERAGE({rng}))/STDEV({rng}),0)"

rows = []
for r, m in enumerate(minions, 2):
    c = m["card"]
    power = f"=Weights!$B$2*{z('J', r)}+Weights!$B$3*{z('G', r)}+Weights!$B$4*{z('H', r)}"
    versus = f"=B{r}-AVERAGEIF($D$2:$D${last},D{r},$B$2:$B${last})"
    verdict = (f'=IF(C{r}>Weights!$B$5,"Strong",IF(C{r}<-Weights!$B$5,"Weak",'
               f'IF(AND(F{r}<=0,H{r}>AVERAGE($H$2:$H${last})),"Situational","")))')
    noisy = "" if m["se"] is None or abs(m["day"]) > 2 * m["se"] else "noisy"
    rows.append([c["name"], power, versus, c["rarity"], verdict, m["median"], m["mean"], m["p90"], m["helps"],
                 percent(m["shrunk"]), percent(m["day"]), m["se"], noisy, m["tripled"], m["pick"], c["size"],
                 config["rarity_cost"][c["rarity"]], m["partners"]])
table(ws, ["Card", "Power", "vs same rarity", "Rarity", "Verdict", "Board: median", "Board: average",
           "Board: ceiling (p90)", "Boards helped", "Day value (adjusted)", "Day value (raw)", "Day ± error",
           "Day confidence", "Tripled: board average", "Bot pick rate", "Size", "Cost", "Best alongside (rough)"],
      rows, [28, 8, 10, 7, 12, 10, 10, 11, 9, 11, 10, 9, 10, 11, 9, 6, 6, 70],
      {1: "0.00", 2: "+0.00;-0.00", 5: PCT, 6: PCT, 7: PCT, 8: "0%", 9: PCT, 10: PCT, 11: "0%", 13: PCT, 14: "0%"})
ws.freeze_panes = "B2"
ws.auto_filter.ref = f"A1:R{last}"
for cond, color in (("greaterThan", "2F5D43"), ("lessThan", "6B3038")):
    formula = "Weights!$B$5" if cond == "greaterThan" else "-Weights!$B$5"
    ws.conditional_formatting.add(f"C2:C{last}", CellIsRule(operator=cond, formula=[formula],
                                  fill=PatternFill("solid", bgColor=color)))

other = wb.create_sheet("Policies & consumables", 1)
rows = []
for items, kind in ((policies, "Policy"), (consumables, "Consumable")):
    for m in collect(items, kind.lower()):
        c = m["card"]
        rows.append([c["name"], kind, c["cost"], percent(m["shrunk"]), percent(m["day"]), m["se"], m["mean"], m["p90"], m["pick"],
                     None if m["shrunk"] is None else f"=D{len(rows) + 2}/C{len(rows) + 2}"])
table(other, ["Card", "Type", "Cost", "Day value (adjusted)", "Day value (raw)", "Day ± error", "Board: average",
              "Board: ceiling (p90)", "Bot pick rate", "Day value per $"], rows,
      [30, 12, 6, 12, 11, 10, 11, 12, 10, 11], {3: PCT, 4: PCT, 5: "0%", 6: PCT, 7: PCT, 8: "0%", 9: "+0.0%;-0.0%"})
other.freeze_panes = "B2"

players = wb.create_sheet("Players & quotas", 2)
rows = []
for tier in ("novice", "average", "sharp"):
    days = [d for d in base if d["tier"] == tier]
    if days:
        rows.append([tier, len(days)] + [st.median(d["rounds_scores"][i] for d in days) for i in range(8)]
                    + [st.median(d["score"] for d in days) / total_quota,
                       mean([d["score"] >= total_quota for d in days])])
table(players, ["Bot", "Days"] + [f"Round {i} median" for i in range(1, 9)] + ["Median day / quota", "Days reaching C+"],
      rows + [["current quota", None] + quotas], [16, 8] + [12] * 10, {10: "0%", 11: "0%"})

check = []
for cid, label in (("_control_weak", "Control: 1 atk / 3s (should be near the bottom)"),
                   ("_control_strong", "Control: 8 atk / 3s (should be near the top)")):
    values, _ = board_values(cid)
    day, se, _n = day_value(cid, "_filler1")
    day = percent(day)
    below = sum(1 for m in minions if m["mean"] is not None and values and m["mean"] < mean(values))
    check.append([label, mean(values), day, f"{below} of {len(minions)}"])
table(players, ["Sanity check", "Board average", "Day value", "Cards it beats on board"], check,
      [], {1: PCT, 2: PCT}, start=8)
players.column_dimensions["A"].width = 48

notes = wb.create_sheet("How to read")
for line in [
    "Board percentages are damage gained as a share of that round's quota. Day percentages are the change in the day's score.",
    "Day values drop each card's best and worst pair, because one runaway day can otherwise decide the result.",
    "Board: the card is put on boards bots really built, and compared with a vanilla body of the same size (3, 6 or 9 atk / 3s).",
    "Day: bots play a whole day with the card handed over free, compared with the same day handed the vanilla body. Catches money, growth and Handover.",
    "Policies and consumables are compared with nothing instead of a vanilla body.",
    "Power mixes the two as z-scores (0 is an average minion). Change the mix on the Weights sheet.",
    "vs same rarity is the balancing number: a Legendary should beat a Common, so compare within rarity.",
    "Situational: does nothing or worse on most boards, but much on some. Read 'Best alongside'.",
    "Noisy day values are within two standard errors of zero. Run more pairs before acting on them.",
    "Bots are not people. Combos they can't find or arrange will look weaker than they are.",
]:
    notes.append([line])
    notes.cell(notes.max_row, 1).font = Font(name="Arial")
notes.column_dimensions["A"].width = 140
# Dim theme: dark cells with soft light text everywhere, well past the data.
dim = PatternFill("solid", fgColor="2B2D31")
edge = Side(style="thin", color="45484F")
for sheet in wb.worksheets:
    sheet.sheet_view.showGridLines = False
    for row in sheet.iter_rows(min_row=1, max_row=max(sheet.max_row + 60, 120), max_col=max(sheet.max_column + 12, 32)):
        for cell in row:
            header = cell.fill.fgColor.rgb.endswith("30343F")
            cell.fill = PatternFill("solid", fgColor="1E1F23") if header else dim
            blue = cell.font.color is not None and str(cell.font.color.rgb).endswith("0000FF")
            cell.font = Font(name="Arial", bold=header, color="7FB2FF" if blue else "D8D8D8")
            cell.border = Border(left=edge, right=edge, top=edge, bottom=edge)
out = run_dir / "balance_report.xlsx"
wb.save(out)
print(out, f"- {len(base)} days, {sum(k.startswith('grant') for k in done)} paired days")
