extends SceneTree
## Builds Overnight Maintenance's freestyle sound pool from the original vocal
## chops (assets/mus/stage1/hop/1..126.ogg, one word each, in song order):
## copies the punchy words into assets/mus/stage1/freestyle/ and writes
## "clips" + "freestyle_acts" (+ per-button "freestyle" fallbacks) into the
## level and the Studio project. Run once (rerunnable):
##   Godot --headless --path . -s res://tools/setup_freestyle.gd

const CHOPS := "res://assets/mus/stage1/hop"
const OUT := "res://assets/mus/stage1/freestyle"
const LEVEL := "res://levels/overnight/level.json"
const PROJECT := "res://studio_projects/overnight.hopstudio"

## The word in each chop, in order (chop 1 = index 0).
const WORDS := [
	# Lesson 1
	"sweep", "mop", "wipe", "dry", "sweep", "wipe", "mop", "dry",
	# Lesson 2
	"spray", "glass", "bag", "trash", "sort", "books", "wax", "back",
	"spray", "glass", "wax", "back", "sort", "books", "bag", "trash",
	# Lesson 3, one row per line
	"sweep", "that", "dust", "up", "in", "the", "pan",
	"mop", "that", "floor", "all", "spick", "span",
	"wipe", "that", "table", "with", "both", "my", "hands",
	"dry", "them", "down", "then", "do", "again",
	"sweep", "that", "dust", "up", "into", "the", "pan",
	"wipe", "that", "table", "with", "both", "my", "hands",
	"mop", "that", "floor", "all", "spick", "span",
	"good", "job", "me", "i", "did", "again",
	"spray", "the", "glass", "and", "dont", "streaks",
	"bag", "the", "trash", "all", "nice", "neat",
	"sort", "these", "books", "al", "pha", "betically",
	"ill", "wax", "those", "back", "floors", "de", "finitely",
	"spray", "the", "glass", "and", "dont", "streaks",
	"sort", "these", "books", "al", "pha", "betically",
	"ill", "wax", "those", "back", "floors", "de", "finitely",
	"bag", "this", "trash", "all", "nice", "neat",
]

## Punchy words per cleaning move (filler like "the"/"that" is left out).
const ACT_WORDS := {
	"sweep": ["sweep", "dust", "pan"],
	"mop": ["mop", "floor", "span"],
	"wipe": ["wipe", "table", "hands"],
	"dry": ["dry", "down", "again"],
	"spray": ["spray", "glass", "streaks"],
	"bag": ["bag", "trash", "neat"],
	"sort": ["sort", "books"],
	"wax": ["wax", "back", "floors"],
	"cheer": ["good", "job", "me"],
}
## When a line has no move, each button riffs on its own move's words.
const BUTTON_ACT := {"west": "sweep", "south": "mop", "east": "wipe", "north": "dry", "l": "bag", "r": "spray"}


func _initialize() -> void:
	if WORDS.size() != 126:
		print("word list has ", WORDS.size(), " entries, expected 126")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var wanted := {}
	for words: Array in ACT_WORDS.values():
		for w in words:
			wanted[w] = true
	var clips := {}       # clip name -> res path
	var by_word := {}     # word -> [clip names]
	for i in WORDS.size():
		var w: String = WORDS[i]
		if not wanted.has(w):
			continue
		var name := "%s_%d" % [w, i + 1]
		var src := CHOPS.path_join("%d.ogg" % (i + 1))
		var dst := OUT.path_join(name + ".ogg")
		DirAccess.copy_absolute(ProjectSettings.globalize_path(src), ProjectSettings.globalize_path(dst))
		clips[name] = dst
		if not by_word.has(w):
			by_word[w] = []
		by_word[w].append(name)
	# Pools interleave the words (sweep, dust, pan, sweep, dust...) so a riff
	# never says the same word twice in a row.
	var acts := {}
	for act: String in ACT_WORDS:
		var lists: Array = []
		for w in ACT_WORDS[act]:
			lists.append(by_word.get(w, []).duplicate())
		var pool: Array = []
		var any := true
		while any:
			any = false
			for l: Array in lists:
				if not l.is_empty():
					pool.append(l.pop_front())
					any = true
		acts[act] = pool
	var buttons := {}
	for b: String in BUTTON_ACT:
		buttons[b] = acts[BUTTON_ACT[b]]
	for pair in [[LEVEL, false], [PROJECT, true]]:
		var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(pair[0]))
		var c := {}
		for k in clips:
			c[k] = ProjectSettings.globalize_path(clips[k]) if pair[1] else clips[k]
		d["clips"] = c
		d["freestyle_acts"] = acts
		d["freestyle"] = buttons
		var f := FileAccess.open(pair[0], FileAccess.WRITE)
		f.store_string(JSON.stringify(d, "\t"))
		f.close()
	print("copied %d chops into %s" % [clips.size(), OUT])
	for act in acts:
		print("  %-6s %2d clips: %s" % [act, acts[act].size(), ", ".join(PackedStringArray(acts[act].slice(0, 6)))])
	quit()
