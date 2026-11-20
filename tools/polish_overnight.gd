extends SceneTree
## Polish pass over the charted Overnight Maintenance project, without
## touching any note's timing or button:
## - notes with no word get the word Hop/Binn actually sing there (from the
##   chop map), and notes with no move get their line's cleaning move;
## - writes the Studio project back and rebuilds levels/overnight/level.json
##   from it (paths pointing at the original assets).
## Usage: Godot --headless --path . -s res://tools/polish_overnight.gd [-- --write]

const PROJECT := "res://studio_projects/overnight.hopstudio"
const LEVEL := "res://levels/overnight/level.json"

## Player words per Lesson 3 response, in order, with the beat each starts on
## (where its vocal chop sits in hopfull.ogg, 110 BPM).
const L3_WORDS := {
	120.0: [[0, "Sweep"], [0.5, "that"], [1, "dust"], [1.5, "up"], [2, "in the"], [2.75, "pan"]],
	128.0: [[0, "Mop"], [0.5, "that"], [1, "floor"], [1.5, "all"], [2, "spick and"], [2.75, "span"]],
	136.0: [[0, "Wipe"], [0.5, "that"], [0.875, "table"], [1.5, "with"], [2, "both"], [2.375, "my"], [2.75, "hands"]],
	144.0: [[0, "Dry"], [0.5, "them"], [1, "down"], [1.5, "then"], [2, "do"], [2.6667, "it again"]],
	152.0: [[0, "Sweep"], [0.5, "that"], [1, "dust"], [1.5, "up"], [2, "into"], [2.5, "the"], [2.6667, "pan"]],
	160.0: [[0, "Wipe"], [0.5, "that"], [0.875, "table"], [1.5, "with"], [2, "both"], [2.375, "my"], [2.6667, "hands"]],
	168.0: [[0, "Mop"], [0.375, "that"], [0.875, "floor"], [1.5, "all"], [2, "spick and"], [2.75, "span"]],
	176.0: [[0, "Good"], [0.5, "job"], [1, "me"], [1.5, "I"], [2, "did it"], [2.75, "again"]],
	184.0: [[0, "Spray"], [0.5, "the"], [1, "glass"], [1.5, "and"], [2, "don't leave"], [2.75, "streaks"]],
	192.0: [[0, "Bag"], [0.5, "the"], [1, "trash"], [1.5, "all"], [2, "nice and"], [2.75, "neat"]],
	200.0: [[0, "Sort"], [0.5, "these"], [1, "books"], [1.5, "alpha-"], [2, "-bet-"], [2.75, "-ically"]],
	208.0: [[-0.5, "I'll"], [0, "wax"], [0.5, "those"], [1, "back"], [1.5, "floors"], [2, "defi-"], [2.75, "-nitely"]],
	216.0: [[0, "Spray"], [0.5, "the"], [0.875, "glass"], [1.5, "and"], [2, "don't leave"], [2.75, "streaks"]],
	224.0: [[0, "Sort"], [0.5, "these"], [1, "books"], [1.5, "alpha-"], [2, "-bet-"], [2.75, "-ically"]],
	232.0: [[-0.5, "I'll"], [0, "wax"], [0.5, "those"], [1, "back"], [1.5, "floors"], [2, "defi-"], [2.75, "-nitely"]],
	240.0: [[0, "Bag"], [0.5, "this"], [1, "trash"], [1.5, "all"], [2, "nice and"], [2.75, "neat"]],
}

## Where Binn's line differs from Hop's, by response start: player word -> teacher word.
const TEACHER_SWAPS := {
	120.0: {"in the": "into the"},
	136.0: {"my": "your"},
	160.0: {"my": "your"},
	176.0: {"Good": "good", "job": "job", "me": "you've", "I": "you've", "did it": "done it"},
	184.0: {"the": "that"},
	192.0: {"the": "that"},
	200.0: {"these": "those"},
	216.0: {"the": "that"},
	224.0: {"these": "those"},
	240.0: {"this": "our"},
}

var changes: Array[String] = []
var far: Array[String] = []


func word_at(resp: float, rel: float) -> String:
	var best := ""
	var bd := 0.2
	for w: Array in L3_WORDS.get(resp, []):
		var d := absf(float(w[0]) - rel)
		if d < bd:
			bd = d
			best = w[1]
	return best


func onset_gap(resp: float, rel: float) -> float:
	var bd := 99.0
	for w: Array in L3_WORDS.get(resp, []):
		bd = minf(bd, absf(float(w[0]) - rel))
	return bd


func main_act(notes: Array) -> String:
	var count := {}
	for n: Dictionary in notes:
		var a := str(n.get("act", ""))
		if not a.is_empty():
			count[a] = int(count.get(a, 0)) + 1
	var best := ""
	for a: String in count:
		if best.is_empty() or count[a] > count[best]:
			best = a
	return best


func polish(chart: Dictionary) -> void:
	for p: Dictionary in chart.phrases:
		if bool(p.get("solo", false)):
			continue
		var resp := float(p.start) + float(p.length)
		var act := main_act(p.response) if not main_act(p.response).is_empty() else main_act(p.notes)
		for lane in ["notes", "response"]:
			for n: Dictionary in p[lane]:
				var rel := float(n.b)
				var where := "beat %s %s %s" % [str(resp + rel - (float(p.length) if lane == "notes" else 0.0)), "Binn" if lane == "notes" else "Hop", n.btn]
				if str(n.get("text", "")).is_empty() and L3_WORDS.has(resp):
					var w := word_at(resp, rel)
					if lane == "notes":
						w = TEACHER_SWAPS.get(resp, {}).get(w, w)
					if not w.is_empty():
						n["text"] = w
						changes.append("%s: word '%s'" % [where, w])
				if str(n.get("act", "")).is_empty() and not act.is_empty():
					n["act"] = act
					changes.append("%s: move '%s'" % [where, act])
				if lane == "response" and L3_WORDS.has(resp) and onset_gap(resp, rel) > 0.1:
					far.append("%s (%s): %.0f ms from the nearest word start" % [where, n.get("text", ""), onset_gap(resp, rel) * 60000.0 / 110.0])


func localize(v: Variant) -> Variant:
	var root := ProjectSettings.globalize_path("res://")
	if v is String and (v as String).begins_with(root):
		return "res://" + (v as String).trim_prefix(root)
	if v is Dictionary:
		for k in v:
			v[k] = localize(v[k])
	elif v is Array:
		for i in v.size():
			v[i] = localize(v[i])
	return v


func _initialize() -> void:
	var write := "--write" in OS.get_cmdline_user_args()
	var proj: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PROJECT))
	polish(proj.chart)
	print("%d additions:" % changes.size())
	for c in changes:
		print("  ", c)
	print("%d notes sit more than ~55 ms off a word start (left as you charted them):" % far.size())
	for f in far:
		print("  ", f)
	if not write:
		print("(dry run; pass -- --write to save)")
		quit()
		return
	var f := FileAccess.open(PROJECT, FileAccess.WRITE)
	f.store_string(JSON.stringify(proj, "\t"))
	f.close()
	var lvl: Dictionary = localize(proj.duplicate(true))
	lvl["format"] = LevelPackage.FORMAT
	var g := FileAccess.open(LEVEL, FileAccess.WRITE)
	g.store_string(JSON.stringify(lvl, "\t"))
	g.close()
	print("wrote ", PROJECT, " and ", LEVEL)
	quit()
