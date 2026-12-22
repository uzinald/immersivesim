"""Rewrites the card rows of docs/work_card_game_card_library.xlsx from minigame/data/*.json,
keeping the workbook's styling. Run after any card change:  python tools/sync_card_sheet.py
Add --check to only list differences (exit code 1 if any). Needs openpyxl."""
import json, pathlib, re, sys
from copy import copy
import openpyxl
from openpyxl.utils import get_column_letter

ROOT = pathlib.Path(__file__).resolve().parent.parent
SHEET = ROOT / "docs/work_card_game_card_library.xlsx"
load = lambda name: json.loads((ROOT / f"minigame/data/{name}.json").read_text(encoding="utf-8"))
config = load("config")
cards, policies, consumables = load("cards"), load("policies"), load("consumables")
RARITY = {"C": "Common", "R": "Rare", "E": "Epic", "L": "Legendary"}
TYPE = {"round": "⏱", "day": "📅", "instant": "⚡", "attachment": "📌"}
group = lambda card: config["departments"].get(card.get("dept", ""), "Neutral")

rows = []
for c in cards:
    rows.append([c["name"], "Minion", group(c), c["tribe"] or "None", c["size"], RARITY[c["rarity"]],
                 c["atk"], c["timer"], config["rarity_cost"][c["rarity"]], "—", c["text"]])
for c in cards:
    if "triple" in c:
        t = c["triple"]
        rows.append([c["name"], "Tripled", "Tripled cards", "—", "—", "—", t.get("atk", c["atk"]),
                     t.get("timer", c["timer"]), None, "—", t["text"]])
for p in policies:
    rows.append([p["name"], "Policy", group(p), "—", "—", "—", None, None, p["cost"], "—", p["text"]])
for c in consumables:
    rows.append([c["name"], "Consumable", "Equip" if c["use"] == "equip" else "One use", "—", "—", "—",
                 None, None, c["cost"], TYPE[c["duration"]], c["text"]])

plain = lambda v: re.sub(r"\*", "", str(v)).replace("’", "'").replace("“", '"').replace("”", '"').strip() if v is not None else ""
wb = openpyxl.load_workbook(SHEET)
master = wb["All Cards"]
old = {(plain(r[0]), r[1]): list(r) for r in master.iter_rows(min_row=5, values_only=True) if r[0]}
differences = []
for row in rows:
    before = old.get((plain(row[0]), row[1]))
    if before is None:
        differences.append(f"new: {row[0]} ({row[1]})")
        continue
    row[0] = before[0]  # keep the sheet's typography for names
    for i, label in ((4, "size"), (5, "rarity"), (6, "attack"), (7, "swing"), (8, "cost"), (10, "text")):
        if plain(before[i]) != plain(row[i]):
            differences.append(f"{row[0]} {label}: sheet {before[i]!r} -> build {row[i]!r}")
    if plain(before[10]) == plain(row[10]):
        row[10] = before[10]  # keep the sheet's own formatting of unchanged text
differences += [f"not in build: {k[0]} ({k[1]})" for k in old if k not in {(plain(r[0]), r[1]) for r in rows}]
if "--check" in sys.argv:
    print("\n".join(differences) or "Spreadsheet matches the build.")
    sys.exit(1 if differences else 0)

def fill(ws, wanted):
    table = next(iter(ws.tables.values()))
    end = ws.max_row
    styles = {}
    for r in range(5, end + 1):
        key = (ws.cell(r, 2).value, ws.cell(r, 6).value)
        look = ([copy(ws.cell(r, c)._style) for c in range(1, 12)], ws.row_dimensions[r].height)
        styles.setdefault(key, look)
        styles.setdefault((key[0], None), look)
    fallback = next(iter(styles.values()))
    ws.delete_rows(5, end)
    for r, row in enumerate(wanted, 5):
        look, height = styles.get((row[1], row[5]), styles.get((row[1], None), fallback))
        for c, value in enumerate(row, 1):
            cell = ws.cell(r, c, value)
            cell._style = copy(look[c - 1])
        ws.row_dimensions[r].height = height
    table.ref = f"A4:{get_column_letter(11)}{len(wanted) + 4}"
    if table.autoFilter:
        table.autoFilter.ref = table.ref

fill(master, rows)
for name, category in (("Minions", "Minion"), ("Tripled", "Tripled"), ("Policies", "Policy"),
                       ("Consumables", "Consumable")):
    fill(wb[name], [r for r in rows if r[1] == category])
last = len(rows) + 4
for line in wb["Overview"].iter_rows():
    for cell in line:
        if isinstance(cell.value, str) and cell.value.startswith("="):
            cell.value = cell.value.replace("124", str(last))
overview = wb["Overview"]
overview["A4"] = "CARDS IN SET (CAP 120)"
overview["A5"] = f"=COUNTA('All Cards'!A5:A{last})-COUNTIF('All Cards'!B5:B{last},\"Tripled\")"
wb.save(SHEET)
print(f"{len(rows)} rows written ({len(cards) + len(policies) + len(consumables)} cards in the set).")
