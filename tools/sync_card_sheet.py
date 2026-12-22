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
names = config["departments"]
group = lambda card: names[card["depts"][0]] if card.get("depts") else "Neutral"

rows = []
for c in cards:
    rows.append([c["name"], "Minion", group(c), " · ".join(names[d] for d in c["depts"]) or "None", c["size"], RARITY[c["rarity"]],
                 c["atk"], c["timer"], config["rarity_cost"][c["rarity"]], "—", c["text"]])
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
for name, category in (("Minions", "Minion"), ("Policies", "Policy"),
                       ("Consumables", "Consumable")):
    fill(wb[name], [r for r in rows if r[1] == category])
if "Tripled" in wb.sheetnames:
    del wb["Tripled"]
last = len(rows) + 4
for line in wb["Overview"].iter_rows():
    for cell in line:
        if isinstance(cell.value, str) and cell.value.startswith("="):
            cell.value = cell.value.replace("124", str(last))
overview = wb["Overview"]
overview["A4"] = "CARDS IN SET (CAP 120)"
overview["A5"] = f"=COUNTA('All Cards'!A5:A{last})"
overview["I11"] = overview["J11"] = None
# Departments: one table per set, stacked, so every card reads left to right.
from openpyxl.styles import Alignment, Border, Font, PatternFill, Side

if "Departments" in wb.sheetnames:
    del wb["Departments"]
sheet = wb.create_sheet("Departments", 1)
sheet.sheet_view.showGridLines = False
COLORS = {"exec": "D48C29", "records": "3D85CC", "break": "CC5773", "it": "4D9999", "sched": "7366CC",
          "hr": "9E57AD", "mkt": "DB6B2E", "sales": "4C9E57", "night": "47548C", "": "64748B"}
RARITY_FILL = {"C": "334155", "R": "6B5B2A", "E": "4C2A75", "L": "8A5A12"}
HEADS = ["CARD", "RARITY", "SIZE", "ATK", "SWING", "COST", "ALSO IN", "DESCRIPTION"]
WIDTHS = [30, 12, 6, 6, 8, 7, 14, 100]
edge = Side(style="thin", color="0F172A")
for column, width in enumerate(WIDTHS, 1):
    sheet.column_dimensions[get_column_letter(column)].width = width

def line(row, values, fill, bold=False, color="F1F5F9", size=11, merge=False, height=None):
    for column in range(1, len(HEADS) + 1):
        value = values[column - 1] if column <= len(values) else None
        cell = sheet.cell(row, column, value)
        cell.fill = PatternFill("solid", fgColor=fill)
        cell.border = Border(top=edge, bottom=edge)
        cell.font = Font(bold=bold, color=color, size=size)
        cell.alignment = Alignment(vertical="center", wrap_text=column == len(HEADS) and not merge,
                                   horizontal="center" if 2 <= column <= 6 and not merge else "left")
    if merge:
        sheet.merge_cells(start_row=row, start_column=1, end_row=row, end_column=len(HEADS))
    if height:
        sheet.row_dimensions[row].height = height

def fit(text):  # Excel doesn't grow rows for wrapped text by itself
    return 18 * max(1, -(-len(text) // 95))

sections = list(config["departments"].items()) + [("", "Neutral")]
row = 3
starts = []
for dept, name in sections:
    members = sorted((c for c in cards if (dept in c["depts"] if dept else not c["depts"])),
                     key=lambda c: ("CREL".index(c["rarity"]), c["name"]))
    starts.append((name, row, dept))
    line(row, [f"{name.upper()}   ({len(members)} minions)"], COLORS[dept], True, "FFFFFF", 16, True, 26)
    row += 1
    for count, bonus in config["bonuses"].get(dept, []):
        line(row, [f"      {count} desks:   {bonus}"], "1E293B", False, "93C5FD", 11, True, 18)
        row += 1
    line(row, HEADS, "0F172A", True, "93C5FD")
    row += 1
    for c in members:
        other = ", ".join(config["departments"][d] for d in c["depts"] if d != dept)
        line(row, [c["name"], RARITY[c["rarity"]], c["size"], c["atk"], f'{c["timer"]}s',
                   f'${config["rarity_cost"][c["rarity"]]}', other or "—", c["text"]],
             RARITY_FILL[c["rarity"]], height=fit(c["text"]))
        row += 1
    extras = [(p["name"], "Policy", p) for p in policies if (dept in p["depts"] if dept else not p["depts"])]
    if not dept:
        extras += [(c["name"], "Equip" if c["use"] == "equip" else "One use", c) for c in consumables]
    for title, kind, item in extras:
        line(row, [title, kind, None, None, None, f'${item["cost"]}', None, item["text"]], "1E3A4A",
             height=fit(item["text"]))
        row += 1
    row += 2

# Jump links, five to a row.
for r in (1, 2):
    line(r, [], "0F172A", height=20)
for index, (name, start, dept) in enumerate(starts):
    cell = sheet.cell(1 + index // 5, (1, 2, 4, 7, 8)[index % 5], name)
    cell.hyperlink = f"#Departments!A{start}"
    cell.font = Font(bold=True, color=COLORS[dept], underline="single")
    cell.alignment = Alignment(horizontal="left")
sheet.freeze_panes = "A3"
sheet.page_setup.orientation = "landscape"
sheet.page_setup.fitToHeight = 0
sheet.sheet_properties.pageSetUpPr.fitToPage = True
wb.save(SHEET)
print(f"{len(rows)} rows written ({len(cards) + len(policies) + len(consumables)} cards in the set).")
