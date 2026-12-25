extends RefCounted
## Rules text with keywords in bold and numbers in their own colour, drawn straight onto a canvas
## or turned into BBCode for a RichTextLabel.

const FONT := preload("res://art/fonts/komika_title.ttf")

## Colours on paper (cards) and on dark panels.
const NUMBER_INK := Color(0.82, 0.13, 0.04)
const KEYWORD_INK := Color(0.07, 0.20, 0.62)
const NUMBER_LIGHT := Color(1.0, 0.76, 0.22)
const KEYWORD_LIGHT := Color(0.52, 0.84, 1.0)

const KEYWORDS := {
	"Haste": "Cuts 1s or more off the current swing.",
	"Jam": "Loses its next N attacks. The timer still restarts.",
	"Fix": "Removes Jam, then attacks immediately.",
	"Meeting": "Timer pauses; the next attack gets +3 atk per second spent.",
	"Forms": "Each Form is +1 atk. Maximum 40.",
	"Snack": "Adds to the shared Snacks. Resets each fight.",
	"Eat": "Spends Snacks for the bonus when attacking.",
	"Credit": "The target attacks again.",
	"Burnout": "Leaves after N attacks; returns next round.",
	"Promote": "After N attacks in a day, gains the bonus for the day.",
	"Onboarding": "No attacks for the first N seconds.",
	"Deadline": "Active in the last N seconds.",
	"Overtime": "Keeps attacking after the fight ends.",
	"Remote": "Works only from reserves; atk does no damage.",
	"Handover": "Happens when you sell it.",
	"Gossip": "Copies the left neighbor's keywords.",
	"Triplets": "Three copies merge into one Tripled card.",
	"Hiring Bonus": "Happens when you buy it from the shop.",
	"Echo": "Its effect happens twice. Its atk scores once.",
	"Sync": "Triggers when another minion's natural swing lands on the same tick. It does not multiply damage.",
	"Buzz": "Gains atk each time any other keyword triggers.",
}

const _PATTERN := "(?<num>[+\\-]?\\$?\\d+(?:\\.\\d+)?(?:%|s\\b|x\\b)?)|(?<kw>\\b(?:Haste|Jammed|Jam|Fixed|Fix|Meetings|Meeting|Forms|Snacks|Snack|Eats|Eat|Credits|Credit|Burnout|burned-out|Promote|Onboarding|Deadline|Overtime|Remote|Handover|Gossip|Triplets|Tripled|Hiring|Echo|Buzz|Sync|Credited)\\b|\\bBonus(?=:))"

static var _regex: RegEx
static var _bold: FontVariation
static var _layouts := {}


static func bold_font() -> Font:
	if _bold == null:
		_bold = FontVariation.new()
		_bold.base_font = FONT
		_bold.variation_embolden = 0.9
	return _bold


## Splits one word into [text, kind] runs; kind is "", "num" or "kw".
static func _runs(word: String) -> Array:
	if _regex == null:
		_regex = RegEx.create_from_string(_PATTERN)
	var out: Array = []
	var at := 0
	for found: RegExMatch in _regex.search_all(word):
		if found.get_start() > at:
			out.append([word.substr(at, found.get_start() - at), ""])
		out.append([found.get_string(), "num" if found.get_string("num") != "" else "kw"])
		at = found.get_end()
	if at < word.length():
		out.append([word.substr(at), ""])
	return out


static func bbcode(text: String, number := NUMBER_LIGHT, keyword := KEYWORD_LIGHT) -> String:
	var words: Array = []
	for word: String in text.split(" "):
		var line := ""
		for run: Array in _runs(word):
			match run[1]:
				"num":
					line += "[color=#%s]%s[/color]" % [number.to_html(false), run[0]]
				"kw":
					line += "[b][color=#%s]%s[/color][/b]" % [keyword.to_html(false), run[0]]
				_:
					line += run[0]
		words.append(line)
	return " ".join(words)


static func _width(run: Array, size: int) -> float:
	var font: Font = bold_font() if run[1] != "" else FONT
	return font.get_string_size(run[0], HORIZONTAL_ALIGNMENT_LEFT, -1, size).x


## Word-wraps at the largest size that fits the box. Returns {size, lines}.
static func _layout(text: String, box: Vector2, size: int) -> Dictionary:
	var key := "%s|%d|%d|%d" % [text, int(box.x), int(box.y), size]
	if _layouts.has(key):
		return _layouts[key]
	var at := size
	var lines: Array = []
	while true:
		lines = [[]]
		var x := 0.0
		var space := FONT.get_string_size(" ", HORIZONTAL_ALIGNMENT_LEFT, -1, at).x
		var too_wide := false
		for word: String in text.split(" "):
			var runs := _runs(word)
			var width := 0.0
			for run: Array in runs:
				width += _width(run, at)
			too_wide = too_wide or width > box.x
			if x > 0.0 and x + width > box.x:
				lines.append([])
				x = 0.0
			for run: Array in runs:
				lines[-1].append([run[0], run[1], x])
				x += _width(run, at)
			x += space
		if at <= 16 or (not too_wide and lines.size() * FONT.get_height(at) * 0.94 <= box.y):
			break
		at -= 2
	_layouts[key] = {"size": at, "lines": lines}
	return _layouts[key]


static func draw(canvas: CanvasItem, text: String, box: Rect2, size: int, ink: Color,
		number := NUMBER_INK, keyword := KEYWORD_INK) -> void:
	var laid := _layout(text, box.size, size)
	var at: int = laid.size
	var y := box.position.y + FONT.get_ascent(at)
	for line: Array in laid.lines:
		for run: Array in line:
			var font: Font = bold_font() if run[1] != "" else FONT
			var color := ink if run[1] == "" else (number if run[1] == "num" else keyword)
			canvas.draw_string(font, Vector2(box.position.x + run[2], y), run[0],
					HORIZONTAL_ALIGNMENT_LEFT, -1, at, color)
		y += FONT.get_height(at) * 0.94
