extends SceneTree
## One-off generator for levels/overnight/level.json (Overnight Maintenance).
## Note times come from where the 126 vocal chops sit in hopfull.ogg
## (110 BPM, beat 1 at 0.0191 s). Run:
##   Godot --headless --path . -s res://tools/gen_overnight.gd
## Re-running overwrites level.json, so edit the level in Hop Studio afterwards
## instead of here.

const W := "west"
const S := "south"
const E := "east"
const N := "north"
const L := "l"
const R := "r"

var subs: Array = []


func note(b: float, btn: String, text: String, act: String) -> Dictionary:
	var n := {"b": b, "btn": btn, "text": text}
	if not act.is_empty():
		n["act"] = act
	return n


func sub(b: float, ln: float, text: String, who: String) -> void:
	subs.append({"b": b, "len": ln, "text": text, "who": who})


func solo(start: float, length: float, notes: Array) -> Dictionary:
	return {"start": start, "length": length, "solo": true, "notes": notes, "response": []}


func _lead(line: String) -> float:
	for w in ["Yeah", "And then", "That's why", "And now", "Here we go"]:
		if line.begins_with(w):
			return 1.5
	for w in ["Now", "And"]:
		if line.begins_with(w):
			return 0.5
	return 0.0


func _initialize() -> void:
	var warm: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://levels/warmup/level.json"))
	var phrases: Array = []

	# Intro (teacher solo)
	phrases.append(solo(2.0, 18.0, [note(1.5, N, "", "point"), note(5.5, E, "", ""), note(9.5, W, "", "point"), note(13.5, S, "", "")]))
	var intro := ["Alright, alright, let's get down to flow", "Sun down, moon out, so we rock and roll",
		"We got eight more hours, so grab a hold", "Of that broom and pan, cause here we go"]
	for i in 4:
		sub(3.5 + 4 * i, 4.0, intro[i], "teacher")

	# Lesson 1: one word each, 2-beat halves
	var l1t := ["Sweep", "Mop", "Wipe", "Dry", "And again, now sweep", "Wipe", "Mop", "Dry"]
	var l1 := ["sweep", "mop", "wipe", "dry", "sweep", "wipe", "mop", "dry"]
	var b1 := {"sweep": W, "mop": S, "wipe": E, "dry": N}
	for k in 8:
		var st := 20.0 + 4 * k
		var a: String = l1[k]
		var word := a.capitalize()
		phrases.append({"start": st, "length": 2.0,
			"notes": [note(0, b1[a], word + "!", a)], "response": [note(0, b1[a], word, a)]})
		sub(st - (1.5 if k == 4 else 0.0), 3.5 if k == 4 else 2.0, l1t[k], "teacher")
		sub(st + 2, 2.0, word, "player")

	# Bridge 1
	phrases.append(solo(52.0, 16.0, [note(0.0, N, "", "point"), note(4.0, E, "", ""), note(8.0, W, "", "point"), note(12.0, S, "", "")]))
	var br1 := ["That's how we do it, just keep it movin'", "We got no time, so keep it groovin'",
		"There's much to do, so don't be snoozin'", "Or else your cash, you might be losin'"]
	for i in 4:
		sub(51.5 + 4 * i, 4.0, br1[i], "teacher")

	# Lesson 2: two hits per line, 2-beat halves
	var l2t := ["Spray the glass", "Now bag the trash", "Sort the books", "And wax the back",
		"Here we go, now spray the glass", "Wax the back", "Now sort the books", "And bag the trash"]
	var l2 := ["spray", "bag", "sort", "wax", "spray", "wax", "sort", "bag"]
	var b2 := {"spray": [R, R], "bag": [L, L], "sort": [N, E], "wax": [S, W]}
	var w2 := {"spray": ["Spray", "glass"], "bag": ["Bag", "trash"], "sort": ["Sort", "books"], "wax": ["Wax", "back"]}
	for k in 8:
		var st := 68.0 + 4 * k
		var a: String = l2[k]
		var ns := []
		var rs := []
		for j in 2:
			ns.append(note(j, b2[a][j], w2[a][j] + ("!" if j == 1 else ""), a))
			rs.append(note(j, b2[a][j], w2[a][j], a))
		phrases.append({"start": st, "length": 2.0, "notes": ns, "response": rs})
		var lead := _lead(l2t[k])
		sub(st - lead, 2.0 + lead, l2t[k], "teacher")
		sub(st + 2, 2.0, "%s the %s" % [w2[a][0], w2[a][1]], "player")

	# Bridge 2
	phrases.append(solo(100.0, 16.0, [note(0.0, N, "", "point"), note(4.0, E, "", ""), note(8.0, W, "", "point"), note(12.0, S, "", "")]))
	var br2 := ["Now don't forget, we ain't here for fun", "Gotta get that grind, gotta earn the funds",
		"Now hold on here, we're almost done", "Cause I got 99 problems, but a shift ain't one"]
	for i in 4:
		sub(99.5 + 4 * i, 4.0, br2[i], "teacher")

	# Lesson 3: 4-beat halves. [teacher line, player line, act, [[beat in half, button, word]]]
	var l3 := [
		["Sweep that dust up into the pan", "Sweep that dust up in the pan", "sweep", [[0, W, "Sweep"], [1, W, "dust"], [2.75, S, "pan"]]],
		["Mop that floor all spick and span", "Mop that floor all spick and span", "mop", [[0, S, "Mop"], [1, S, "floor"], [2, E, "spick"], [2.75, E, "span"]]],
		["Wipe that table with both your hands", "Wipe that table with both my hands", "wipe", [[0, E, "Wipe"], [0.875, E, "table"], [2, N, "both"], [2.75, N, "hands"]]],
		["Dry them down, then do it again", "Dry them down, then do it again", "dry", [[0, N, "Dry"], [1, N, "down"], [2, W, "do"], [2.6667, W, "again"]]],
		["Yeah, you gotta sweep that dust up into the pan", "Sweep that dust up into the pan", "sweep", [[0, W, "Sweep"], [1, W, "dust"], [2.6667, S, "pan"]]],
		["And then you wipe that table with both of your hands", "Wipe that table with both my hands", "wipe", [[0, E, "Wipe"], [0.875, E, "table"], [2, N, "both"], [2.6667, N, "hands"]]],
		["Then you mop that floor all spick and span", "Mop that floor all spick and span", "mop", [[0, S, "Mop"], [0.875, S, "floor"], [2, E, "spick"], [2.75, E, "span"]]],
		["Now good job, you've done it again", "Good job me, I did it again", "cheer", [[0, R, "Good"], [0.5, R, "job"], [1, L, "me!"], [2.75, L, "again"]]],
		["Spray that glass and don't leave streaks", "Spray the glass and don't leave streaks", "spray", [[0, R, "Spray"], [1, R, "glass"], [2, E, "don't"], [2.75, E, "streaks"]]],
		["Bag that trash all nice and neat", "Bag the trash all nice and neat", "bag", [[0, L, "Bag"], [1, L, "trash"], [2, S, "nice"], [2.75, S, "neat"]]],
		["Sort those books alphabetically", "Sort these books alphabetically", "sort", [[0, N, "Sort"], [1, N, "books"], [1.5, E, "alpha-"], [2.75, E, "-betically"]]],
		["And wax those back floors definitely", "I'll wax those back floors definitely", "wax", [[-0.5, S, "I'll"], [0, S, "Wax"], [1, S, "back"], [1.5, W, "floors"], [2.75, W, "definitely"]]],
		["That's why we spray that glass and don't leave streaks", "Spray the glass and don't leave streaks", "spray", [[0, R, "Spray"], [0.875, R, "glass"], [2, E, "don't"], [2.75, E, "streaks"]]],
		["Sort those books alphabetically", "Sort these books alphabetically", "sort", [[0, N, "Sort"], [1, N, "books"], [1.5, E, "alpha-"], [2.75, E, "-betically"]]],
		["Now you wax those back floors definitely", "I'll wax those back floors definitely", "wax", [[-0.5, S, "I'll"], [0, S, "Wax"], [1, S, "back"], [1.5, W, "floors"], [2.75, W, "definitely"]]],
		["And now we'll bag our trash all nice and neat", "Bag this trash all nice and neat!", "bag", [[0, L, "Bag"], [1, L, "trash"], [2, S, "nice"], [2.75, S, "neat!"]]],
	]
	for k in l3.size():
		var st := 116.0 + 8 * k
		var row: Array = l3[k]
		var ns := []
		var rs := []
		for nd: Array in row[3]:
			if float(nd[0]) >= 0.0:  # pickups ("I'll") are the player's only
				ns.append(note(nd[0], nd[1], nd[2], row[2]))
			rs.append(note(nd[0], nd[1], nd[2], row[2]))
		phrases.append({"start": st, "length": 4.0, "notes": ns, "response": rs})
		var p_lead := 0.5 if str(row[1]).begins_with("I'll") else 0.0
		var t_lead := _lead(row[0])
		sub(st - t_lead, 4.0 + t_lead, row[0], "teacher")
		sub(st + 4 - p_lead, 4.0 + p_lead, row[1], "player")

	# Outro ad-libs
	phrases.append(solo(244.0, 8.0, [note(1.5, R, "", "cheer"), note(5.0, N, "", "point")]))

	# Each caption ends where the next begins.
	subs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.b < b.b)
	for i in subs.size() - 1:
		subs[i].len = minf(subs[i].len, subs[i + 1].b - subs[i].b)

	var lvl := {
		"format": 1, "id": "overnight", "title": "Overnight Maintenance",
		"bpm": 110.0, "offset": 0.0191, "lead_in": 2.0, "beats_per_bar": 4,
		"set": "library",
		"audio": {"instrumental": "res://assets/mus/stage1/inst.ogg", "teacher": "res://assets/mus/stage1/teacher.ogg",
			"player_full": "res://assets/mus/stage1/hopfull.ogg"},
		"clips": {}, "freestyle": warm.freestyle,
		"roles": warm.roles, "characters": warm.characters,
		"cutscenes": {
			"intro": {"bg": "res://assets/sprites/sets/library/bg_hop_room.png", "steps": [
				{"enter": "hop", "side": "right", "emotion": "sad"},
				{"wait": 0.5},
				{"say": "hop", "emotion": "sad", "speed": 0.6, "text": "Mmmf... five more minutes..."},
				{"wait": 0.6},
				{"say": "hop", "emotion": "surprised", "text": "Wait. Why is it [shake rate=20 level=6]DARK[/shake] out?!"},
				{"say": "hop", "emotion": "surprised", "text": "[b]9:14?![/b] My shift started at NINE!"},
				{"exit": "hop"},
				{"bg": "res://assets/sprites/sets/library/bg_library_door.png"},
				{"enter": "binn", "side": "left"},
				{"say": "binn", "text": "Well, well. You must be the night guy."},
				{"enter": "hop", "side": "right", "emotion": "surprised"},
				{"say": "hop", "emotion": "surprised", "text": "Hop! Yes! Sorry! I, uh... overslept. Into the night. Somehow."},
				{"say": "binn", "text": "Fourteen minutes late on day one. [wave amp=20 freq=5]Bold.[/wave]"},
				{"say": "hop", "emotion": "sad", "text": "Please don't fire me. I need this check. The circuit's entry fee is due Friday."},
				{"say": "binn", "emotion": "happy", "text": "A rapper, huh? Then you'll love this. Everything we do in here, we do [b]on the beat[/b]."},
				{"say": "binn", "text": "I call it, you repeat it. Sweep, mop, wipe, dry."},
				{"say": "binn", "emotion": "happy", "text": "Hit it [wave amp=30 freq=6]right on the beat[/wave]... and if you've got some flavor, [color=#ff4f9a][shake rate=20 level=8]freestyle[/shake][/color] it."},
				{"say": "hop", "emotion": "happy", "text": "Cleaning... but make it bars. I can do that."},
				{"say": "binn", "text": "Grab a broom, rookie. The books are a mess and we've got eight hours."},
			]},
			"outro": {"bg": "res://assets/sprites/sets/library/bg_library_dawn.png", "steps": [
				{"enter": "hop", "side": "right", "emotion": "surprised"},
				{"say": "hop", "emotion": "surprised", "text": "Is that... the sun?"},
				{"enter": "binn", "side": "left", "emotion": "happy"},
				{"say": "binn", "emotion": "happy", "text": "5 A.M. on the dot. Floors shining, glass streak-free, books... [wave amp=20 freq=5]alphabetical.[/wave]"},
				{"say": "binn", "text": "Not bad, rookie. Not bad at all."},
				{"say": "hop", "emotion": "sad", "text": "So... I still have a job?"},
				{"say": "binn", "emotion": "happy", "text": "You've got a job. And payday's Friday."},
				{"say": "hop", "emotion": "happy", "text": "[shake rate=20 level=6]Entry fee, here I come![/shake]"},
				{"say": "binn", "text": "Same time tomorrow. And Hop?"},
				{"say": "binn", "emotion": "happy", "speed": 0.7, "text": "Set [b]two[/b] alarms."},
			]},
		},
		"chart": {"phrases": phrases, "subtitles": subs, "sections": [
			{"b": 18.0, "title": "Lesson 1"}, {"b": 66.0, "title": "Lesson 2"}, {"b": 114.0, "title": "Lesson 3"}]},
	}
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://levels/overnight"))
	var f := FileAccess.open("res://levels/overnight/level.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(lvl, "\t"))
	f.close()
	var tn := 0
	var pn := 0
	for p: Dictionary in phrases:
		tn += p.notes.size()
		pn += p.response.size()
	print("phrases %d, teacher notes %d, player notes %d, subtitles %d" % [phrases.size(), tn, pn, subs.size()])
	quit()
