class_name ChartTimeline
extends Control
## The chart editor's timeline. Rows: bar ruler · steps · phrases ·
## waveforms · teacher lane · player lane · subtitles.
## A phrase is either call & response (teacher half, then player half) or a
## teacher solo (teacher half only). Notes live inside a phrase's halves.
##
## Mouse: click Steps row = add a step marker / select · click Phrases row =
## add a block (current block type) / select · click a lane = add note /
## select · click Subtitles row = add a caption / select (drag its right end
## to resize) · drag anything to move · right-click = delete ·
## click ruler/waveform = move playhead · wheel = scroll · Ctrl+wheel = zoom ·
## middle-drag = pan.

signal selection_changed
signal seek_requested(beat: float)

const GUTTER := 130.0
const RULER_H := 30.0
const STEP_H := 30.0
const PHRASE_H := 34.0
const WAVE_H := 60.0
const LANE_H := 84.0
const SUB_H := 44.0
const CALL_COL := Color("e86f4f")
const SOLO_COL := Color("c9562f")
const RESP_COL := Color("4fa3e8")
const STEP_COL := Color("ffd34f")
const PAPER := Color("fffaf0")

var page: ChartPage
var px_per_beat := 70.0
var scroll_beat := -1.0
var playhead := 0.0
var waves: Array = []  # [{label, peaks, color}]

## What's selected: kind is "", "phrase", "note", "section" or "subtitle".
var sel_kind := ""
var sel_phrase: Variant = null  # Dictionary
var sel_lane := ""              # "notes" | "response"
var sel_note: Variant = null    # Dictionary
var sel_item: Variant = null    # section or subtitle Dictionary
var _drag := {}


func _ready() -> void:
	clip_contents = true
	focus_mode = Control.FOCUS_CLICK
	mouse_filter = Control.MOUSE_FILTER_STOP
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL


# --- Model helpers -----------------------------------------------------------

func _proj() -> Dictionary:
	return Studio.instance.project


func phrases() -> Array:
	return _proj().chart.phrases


## The phrase that holds note dict `n` (null if none).
func phrase_of_note(n: Dictionary) -> Variant:
	for p: Dictionary in phrases():
		for lane in ["notes", "response"]:
			for m: Dictionary in p[lane]:
				if is_same(m, n):
					return p
	return null


func sections() -> Array:
	return _proj().chart.sections


func subtitles() -> Array:
	return _proj().chart.subtitles


func snap_beat(b: float) -> float:
	var s := float(page.snap)
	return roundf(b * s) / s


func beat_x(b: float) -> float:
	return GUTTER + (b - scroll_beat) * px_per_beat


func x_beat(x: float) -> float:
	return (x - GUTTER) / px_per_beat + scroll_beat


static func is_solo(p: Dictionary) -> bool:
	return bool(p.get("solo", false))


## Beats a phrase covers on the timeline.
## Player notes may start up to this many beats before their half (pickups).
const PICKUP := 1.0


static func span(p: Dictionary) -> float:
	return float(p.length) * (1.0 if is_solo(p) else 2.0)


static func half_start(p: Dictionary, lane: String) -> float:
	return float(p.start) + (float(p.length) if lane == "response" else 0.0)


func phrase_at(b: float) -> Variant:
	for p: Dictionary in phrases():
		if b >= float(p.start) and b < float(p.start) + span(p):
			return p
	return null


func phrase_for_half(b: float, lane: String) -> Variant:
	for p: Dictionary in phrases():
		if lane == "response" and is_solo(p):
			continue
		var hs := half_start(p, lane)
		var lo := hs - (PICKUP if lane == "response" else 0.0)
		if b >= lo - 0.0001 and b < hs + float(p.length) - 0.0001:
			return p
	return null


func overlaps(p: Dictionary) -> bool:
	var a0 := float(p.start)
	var a1 := a0 + span(p)
	for q: Dictionary in phrases():
		if is_same(q, p):
			continue
		var b0 := float(q.start)
		if a0 < b0 + span(q) - 0.0001 and b0 < a1 - 0.0001:
			return true
	return false


func sort_all() -> void:
	phrases().sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.start) < float(b.start))
	for p: Dictionary in phrases():
		for lane in ["notes", "response"]:
			(p[lane] as Array).sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.b) < float(b.b))
	sections().sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.b) < float(b.b))
	subtitles().sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.b) < float(b.b))


## Who's performing at a beat: "teacher", "player" or "".
func who_at(b: float) -> String:
	var p: Variant = phrase_at(b)
	if p == null:
		return ""
	return "player" if not is_solo(p) and b >= float(p.start) + float(p.length) else "teacher"


func select(p: Variant, lane := "", n: Variant = null) -> void:
	sel_kind = "" if p == null else ("note" if n != null else "phrase")
	sel_phrase = p
	sel_lane = lane
	sel_note = n
	sel_item = null
	selection_changed.emit()
	queue_redraw()


func select_item(kind: String, item: Dictionary) -> void:
	sel_kind = kind
	sel_phrase = null
	sel_lane = ""
	sel_note = null
	sel_item = item
	selection_changed.emit()
	queue_redraw()


func clear_selection() -> void:
	select(null)


# --- Rows -------------------------------------------------------------------------

func _rows() -> Dictionary:
	var r := {}
	var y := 0.0
	r["ruler"] = Rect2(0, y, size.x, RULER_H)
	y += RULER_H
	r["steps"] = Rect2(0, y, size.x, STEP_H)
	y += STEP_H
	r["phrase"] = Rect2(0, y, size.x, PHRASE_H)
	y += PHRASE_H + 6
	var wr: Array[Rect2] = []
	for _w in waves:
		wr.append(Rect2(0, y, size.x, WAVE_H))
		y += WAVE_H + 4
	r["waves"] = wr
	r["notes"] = Rect2(0, y + 4, size.x, LANE_H)
	y += LANE_H + 12
	r["response"] = Rect2(0, y, size.x, LANE_H)
	y += LANE_H + 8
	r["subs"] = Rect2(0, y, size.x, SUB_H)
	return r


# --- Drawing -------------------------------------------------------------------------

func _draw() -> void:
	var font := get_theme_default_font()
	var rows := _rows()
	draw_rect(Rect2(Vector2.ZERO, size), Color("1b1815"))
	var bpb := int(_proj().get("beats_per_bar", 4))
	var s: int = page.snap

	# Lane backgrounds + phrase halves
	for lane in ["notes", "response"]:
		var lr: Rect2 = rows[lane]
		draw_rect(lr, Color(1, 1, 1, 0.03))
		for p: Dictionary in phrases():
			if lane == "response" and is_solo(p):
				continue
			var col := (SOLO_COL if is_solo(p) else CALL_COL) if lane == "notes" else RESP_COL
			draw_rect(Rect2(beat_x(half_start(p, lane)), lr.position.y, float(p.length) * px_per_beat, lr.size.y), Color(col, 0.14))
	draw_rect(rows["subs"], Color(1, 1, 1, 0.03))
	draw_rect(rows["steps"], Color(1, 1, 1, 0.02))

	# Grid
	var b0 := floori(x_beat(GUTTER)) - 1
	var b1 := ceili(x_beat(size.x)) + 1
	for b in range(b0, b1 + 1):
		for k in s:
			var bb := b + float(k) / s
			var x := beat_x(bb)
			if x < GUTTER:
				continue
			var is_beat := k == 0
			var is_bar := is_beat and posmod(b, bpb) == 0
			var a := 0.28 if is_bar else (0.12 if is_beat else 0.05)
			draw_line(Vector2(x, RULER_H), Vector2(x, size.y), Color(1, 1, 1, a), 1.0)
		if posmod(b, bpb) == 0 and beat_x(b) >= GUTTER:
			draw_string(font, Vector2(beat_x(b) + 4, 21), "bar %d" % (floori(float(b) / bpb) + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(1, 1, 1, 0.8))
		elif beat_x(b) >= GUTTER and px_per_beat > 40:
			draw_string(font, Vector2(beat_x(b) + 3, 21), str(posmod(b, bpb) + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1, 1, 1, 0.4))

	# Steps row: flags with a line running down through the chart.
	var sr: Rect2 = rows["steps"]
	for sec: Dictionary in sections():
		var x := beat_x(float(sec.b))
		if x < GUTTER - 200 or x > size.x:
			continue
		var selected := sel_kind == "section" and is_same(sec, sel_item)
		draw_line(Vector2(x, sr.position.y), Vector2(x, size.y), Color(STEP_COL, 0.55), 2.0)
		var label := str(sec.get("title", ""))
		var w := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x + 16
		var flag := Rect2(x, sr.position.y + 3, w, sr.size.y - 6)
		draw_rect(flag, STEP_COL if selected else Color(STEP_COL, 0.8))
		if selected:
			draw_rect(flag, Color.WHITE, false, 2.0)
		draw_string(font, flag.position + Vector2(8, 18), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color("2b1d14"))

	# Phrases row
	var pr: Rect2 = rows["phrase"]
	for p: Dictionary in phrases():
		var st := float(p.start)
		var L := float(p.length)
		var call_r := Rect2(beat_x(st), pr.position.y + 3, L * px_per_beat, pr.size.y - 6)
		if is_solo(p):
			draw_rect(call_r, Color(SOLO_COL, 0.9))
			for i in range(0, int(call_r.size.x), 14):  # hatching marks solos
				draw_line(call_r.position + Vector2(i, call_r.size.y), call_r.position + Vector2(minf(i + 10, call_r.size.x), 0), Color(1, 1, 1, 0.15), 2.0)
			draw_string(font, call_r.position + Vector2(6, 20), "teacher solo", HORIZONTAL_ALIGNMENT_LEFT, call_r.size.x - 8, 14, Color.WHITE)
		else:
			var resp_r := Rect2(beat_x(st + L), pr.position.y + 3, L * px_per_beat, pr.size.y - 6)
			draw_rect(call_r, Color(CALL_COL, 0.85))
			draw_rect(resp_r, Color(RESP_COL, 0.85))
			draw_string(font, call_r.position + Vector2(6, 20), "teacher", HORIZONTAL_ALIGNMENT_LEFT, call_r.size.x - 8, 14, Color.WHITE)
			draw_string(font, resp_r.position + Vector2(6, 20), "player", HORIZONTAL_ALIGNMENT_LEFT, resp_r.size.x - 8, 14, Color.WHITE)
		if sel_kind == "phrase" and is_same(p, sel_phrase):
			draw_rect(Rect2(call_r.position, Vector2(span(p) * px_per_beat, call_r.size.y)), Color.WHITE, false, 3.0)

	# Waveforms
	var wr: Array = rows["waves"]
	for i in waves.size():
		_draw_wave(wr[i], waves[i])

	# Notes
	_draw_lane(rows["notes"], "notes", font)
	_draw_lane(rows["response"], "response", font)

	# Subtitles
	var ur: Rect2 = rows["subs"]
	for sub: Dictionary in subtitles():
		var x0 := beat_x(float(sub.b))
		var x1 := beat_x(float(sub.b) + float(sub.len))
		if x1 < GUTTER or x0 > size.x:
			continue
		var who := str(sub.get("who", ""))
		var col := CALL_COL if who == "teacher" else (RESP_COL if who == "player" else Color(0.6, 0.6, 0.6))
		var rect := Rect2(x0, ur.position.y + 4, maxf(x1 - x0, 6.0), ur.size.y - 8)
		draw_rect(rect, Color(col, 0.55))
		draw_rect(Rect2(rect.end.x - 6, rect.position.y, 6, rect.size.y), Color(col, 0.95))  # resize handle
		if sel_kind == "subtitle" and is_same(sub, sel_item):
			draw_rect(rect, Color.WHITE, false, 2.0)
		var txt := str(sub.get("text", ""))
		draw_string(font, rect.position + Vector2(6, 24), txt if not txt.is_empty() else "(empty)", HORIZONTAL_ALIGNMENT_LEFT, rect.size.x - 14, 14, Color.WHITE)

	# Gutter labels
	draw_rect(Rect2(0, 0, GUTTER, size.y), Color("2a2622"))
	draw_string(font, Vector2(10, 21), "beats", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(1, 1, 1, 0.6))
	draw_string(font, Vector2(10, sr.get_center().y + 6), "Steps", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, STEP_COL)
	draw_string(font, Vector2(10, pr.get_center().y + 6), "Phrases", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color.WHITE)
	for i in waves.size():
		var r: Rect2 = wr[i]
		draw_string(font, Vector2(10, r.get_center().y + 6), str(waves[i].label), HORIZONTAL_ALIGNMENT_LEFT, GUTTER - 14, 14, waves[i].color)
	var nr: Rect2 = rows["notes"]
	var rr: Rect2 = rows["response"]
	draw_string(font, Vector2(10, nr.get_center().y + 6), "Teacher", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, CALL_COL.lightened(0.2))
	draw_string(font, Vector2(10, rr.get_center().y + 6), "Player", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, RESP_COL.lightened(0.2))
	draw_string(font, Vector2(10, ur.get_center().y + 6), "Subtitles", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color.WHITE)

	# Playhead
	var px := beat_x(playhead)
	if px >= GUTTER:
		draw_line(Vector2(px, 0), Vector2(px, size.y), Color("ffd34f"), 2.0)
		draw_colored_polygon(PackedVector2Array([Vector2(px - 7, 0), Vector2(px + 7, 0), Vector2(px, 10)]), Color("ffd34f"))

	if phrases().is_empty():
		draw_string(font, Vector2(GUTTER + 20, pr.get_center().y + 6),
			"← click here on the Phrases row to add your first block",
			HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("ffd34f"))


func _draw_wave(r: Rect2, w: Dictionary) -> void:
	draw_rect(r, Color(1, 1, 1, 0.02))
	var peaks: PackedFloat32Array = w.peaks
	var off := float(_proj().offset)
	var spb := Studio.instance.spb()
	var cy := r.get_center().y
	var hh := r.size.y * 0.46
	var pts := PackedVector2Array()
	var x := GUTTER
	while x < size.x:
		var t := x_beat(x) * spb + off
		var i := int(t * Waveform.PER_SEC)
		if i >= 0 and i < peaks.size():
			var v := peaks[i] * hh
			pts.append(Vector2(x, cy - v))
			pts.append(Vector2(x, cy + v + 1.0))
		x += 2.0
	if pts.size() >= 2:
		draw_multiline(pts, w.color, 2.0)


func _draw_lane(r: Rect2, lane: String, font: Font) -> void:
	var cy := r.get_center().y - 6
	var spb := Studio.instance.spb()
	for p: Dictionary in phrases():
		var base := half_start(p, lane)
		for n: Dictionary in p[lane]:
			var x := beat_x(base + float(n.b))
			if x < GUTTER - 40 or x > size.x + 40:
				continue
			var lbl := str(n.get("text", ""))
			if lbl.is_empty() and n.has("act"):
				lbl = "(%s)" % n.act
			if lane == "response":
				# the bar shows how much of the take (or the clip) this note sings
				var v := Studio.instance.note_vocal(p, n)
				if not v.is_empty():
					var col := Color(RESP_COL, 0.7) if v[0] == Studio.instance.take_stream() else Color("ffd34f", 0.8)
					draw_rect(Rect2(x, cy + 24, maxf(2.0, v[2] / spb * px_per_beat - 2.0), 7), col)
				if not str(n.get("clip", "")).is_empty():
					lbl = str(n.clip)
				elif v.is_empty():
					lbl = "silent"
			if is_same(n, sel_note):
				draw_circle(Vector2(x, cy), 34, Color(1, 1, 1, 0.45))
			draw_circle(Vector2(x, cy), 27, PAPER)
			ButtonGlyph.draw(self, Vector2(x, cy), str(n.btn), 24.0)
			draw_string(font, Vector2(x - 40, r.end.y - 4), lbl, HORIZONTAL_ALIGNMENT_CENTER, 80, 13,
				Color("ff9a9a") if lbl == "silent" else Color(1, 1, 1, 0.8))


# --- Editing ------------------------------------------------------------------------------

func add_phrase(at: float) -> void:
	var solo: bool = page.block_type == "solo"
	var p := {"start": at, "length": float(page.phrase_len), "notes": [], "response": []}
	if solo:
		p["solo"] = true
	phrases().append(p)
	var blocked := overlaps(p)
	phrases().erase(p)
	if blocked:
		Studio.instance.set_status("No room for that block there (it would overlap another).", true)
		return
	Studio.instance.snapshot()
	phrases().append(p)
	sort_all()
	select(p)


func add_note(lane: String, at: float, btn: String, snapshot := true) -> void:
	var p: Variant = phrase_for_half(at, lane)
	if p == null:
		Studio.instance.set_status("Notes go inside a block: teacher notes in an orange half, player notes in a blue half.", true)
		return
	var rel := at - half_start(p, lane)
	for n: Dictionary in p[lane]:
		if absf(float(n.b) - rel) < 0.001:
			if snapshot:
				Studio.instance.snapshot()
			n["btn"] = btn
			select(p, lane, n)
			return
	if snapshot:
		Studio.instance.snapshot()
	var n := {"b": rel, "btn": btn, "text": ""}
	if lane == "response":
		n["clip"] = ""
	(p[lane] as Array).append(n)
	sort_all()
	select(p, lane, n)


func add_section(at: float) -> void:
	Studio.instance.snapshot()
	var n := 1
	for sec: Dictionary in sections():
		if float(sec.b) < at:
			n += 1
	var sec := {"b": at, "title": "Step %d" % n}
	sections().append(sec)
	sort_all()
	select_item("section", sec)


func add_subtitle(at: float) -> void:
	# Fill up to the next caption (or 4 beats).
	var length := 4.0
	for sub: Dictionary in subtitles():
		var b := float(sub.b)
		if b > at and b - at < length:
			length = b - at
		if b <= at and b + float(sub.len) > at:
			Studio.instance.set_status("There's already a subtitle there; drag its end to make room.", true)
			return
	Studio.instance.snapshot()
	var sub := {"b": at, "len": maxf(length, 1.0 / page.snap), "text": "", "who": who_at(at)}
	subtitles().append(sub)
	sort_all()
	select_item("subtitle", sub)


func delete_selected() -> void:
	match sel_kind:
		"note":
			Studio.instance.snapshot()
			(sel_phrase[sel_lane] as Array).erase(sel_note)
		"phrase":
			Studio.instance.snapshot()
			phrases().erase(sel_phrase)
		"section":
			Studio.instance.snapshot()
			sections().erase(sel_item)
		"subtitle":
			Studio.instance.snapshot()
			subtitles().erase(sel_item)
		_:
			return
	clear_selection()


func nudge_selected(dir: int) -> void:
	if sel_note == null:
		return
	var nb := float(sel_note.b) + dir / float(page.snap)
	if nb < 0.0 or nb >= float(sel_phrase.length):
		return
	Studio.instance.snapshot()
	sel_note["b"] = nb
	sort_all()
	selection_changed.emit()
	queue_redraw()


func _note_at(lane: String, x: float) -> Array:
	for p: Dictionary in phrases():
		var base := half_start(p, lane)
		for n: Dictionary in p[lane]:
			if absf(beat_x(base + float(n.b)) - x) <= 26.0:
				return [p, n]
	return []


func _section_at(x: float) -> Variant:
	var font := get_theme_default_font()
	for sec: Dictionary in sections():
		var x0 := beat_x(float(sec.b))
		var w := font.get_string_size(str(sec.get("title", "")), HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x + 16
		if x >= x0 - 4 and x <= x0 + w:
			return sec
	return null


func _subtitle_at(x: float) -> Variant:
	for sub: Dictionary in subtitles():
		var x0 := beat_x(float(sub.b))
		var x1 := maxf(beat_x(float(sub.b) + float(sub.len)), x0 + 6)
		if x >= x0 and x <= x1 + 2:
			return sub
	return null


# --- Input ------------------------------------------------------------------------------

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_LEFT, MOUSE_BUTTON_WHEEL_RIGHT]:
			var up := mb.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_LEFT]
			if mb.ctrl_pressed:
				var anchor := x_beat(mb.position.x)
				px_per_beat = clampf(px_per_beat * (1.15 if up else 1.0 / 1.15), 8.0, 640.0)
				scroll_beat = anchor - (mb.position.x - GUTTER) / px_per_beat
			else:
				scroll_beat += (-1.0 if up else 1.0) * 60.0 / px_per_beat
			queue_redraw()
			accept_event()
			return
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_press(mb.position)
			else:
				_release()
		elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			_right_click(mb.position)
		elif mb.button_index == MOUSE_BUTTON_MIDDLE:
			_drag = {"kind": "pan", "x": mb.position.x, "scroll": scroll_beat} if mb.pressed else {}
		accept_event()
	elif event is InputEventMouseMotion and not _drag.is_empty():
		_motion((event as InputEventMouseMotion).position)
		accept_event()
	elif event is InputEventKey and event.pressed and not page.playing:
		var k := event as InputEventKey
		if k.keycode == KEY_DELETE or k.keycode == KEY_BACKSPACE:
			delete_selected()
			accept_event()
		elif k.keycode == KEY_LEFT and sel_note != null and k.alt_pressed:
			nudge_selected(-1)
			accept_event()
		elif k.keycode == KEY_RIGHT and sel_note != null and k.alt_pressed:
			nudge_selected(1)
			accept_event()


func _press(pos: Vector2) -> void:
	grab_focus()
	if pos.x < GUTTER:
		return
	var rows := _rows()
	var b := x_beat(pos.x)
	if (rows["ruler"] as Rect2).has_point(pos):
		_seek(pos.x)
		_drag = {"kind": "seek"}
		return
	for r: Rect2 in rows["waves"]:
		if r.has_point(pos):
			_seek(pos.x)
			_drag = {"kind": "seek"}
			return
	if (rows["steps"] as Rect2).has_point(pos):
		var sec: Variant = _section_at(pos.x)
		if sec != null:
			select_item("section", sec)
			_drag = {"kind": "item", "item": sec, "grab": b - float(sec.b), "moved": false}
		else:
			add_section(snap_beat(b))
		return
	if (rows["phrase"] as Rect2).has_point(pos):
		var p: Variant = phrase_at(b)
		if p != null:
			select(p)
			_drag = {"kind": "phrase", "p": p, "grab": b - float(p.start), "orig": float(p.start), "moved": false}
		else:
			add_phrase(snap_beat(b))
		return
	if (rows["subs"] as Rect2).has_point(pos):
		var sub: Variant = _subtitle_at(pos.x)
		if sub != null:
			select_item("subtitle", sub)
			var end_x := beat_x(float(sub.b) + float(sub.len))
			if absf(pos.x - end_x) <= 8.0:
				_drag = {"kind": "resize", "item": sub, "moved": false}
			else:
				_drag = {"kind": "item", "item": sub, "grab": b - float(sub.b), "moved": false}
		else:
			add_subtitle(snap_beat(b))
		return
	for lane in ["notes", "response"]:
		if (rows[lane] as Rect2).has_point(pos):
			var hit := _note_at(lane, pos.x)
			if not hit.is_empty():
				select(hit[0], lane, hit[1])
				_drag = {"kind": "note", "p": hit[0], "n": hit[1], "lane": lane, "moved": false}
				page.audition(hit[1], lane)
			else:
				add_note(lane, snap_beat(b), page.palette)
			return
	clear_selection()


func _seek(x: float) -> void:
	playhead = snap_beat(x_beat(x))
	seek_requested.emit(playhead)
	queue_redraw()


func _first_move() -> void:
	if not _drag.moved:
		Studio.instance.snapshot()
		_drag["moved"] = true


func _motion(pos: Vector2) -> void:
	match str(_drag.kind):
		"seek":
			_seek(pos.x)
		"pan":
			scroll_beat = float(_drag.scroll) - (pos.x - float(_drag.x)) / px_per_beat
		"note":
			var p: Dictionary = _drag.p
			var n: Dictionary = _drag.n
			var base := half_start(p, str(_drag.lane))
			var lo := -PICKUP if str(_drag.lane) == "response" else 0.0
			var nb := clampf(snap_beat(x_beat(pos.x)) - base, lo, float(p.length) - 1.0 / page.snap)
			if absf(nb - float(n.b)) > 0.0001:
				_first_move()
				n["b"] = nb
				selection_changed.emit()
		"phrase":
			var p: Dictionary = _drag.p
			var ns := snap_beat(x_beat(pos.x) - float(_drag.grab))
			if absf(ns - float(p.start)) > 0.0001:
				_first_move()
				p["start"] = ns
				selection_changed.emit()
		"item":
			var it: Dictionary = _drag.item
			var nb := snap_beat(x_beat(pos.x) - float(_drag.grab))
			if absf(nb - float(it.b)) > 0.0001:
				_first_move()
				it["b"] = nb
				selection_changed.emit()
		"resize":
			var it: Dictionary = _drag.item
			var nl := maxf(snap_beat(x_beat(pos.x)) - float(it.b), 1.0 / page.snap)
			if absf(nl - float(it.len)) > 0.0001:
				_first_move()
				it["len"] = nl
				selection_changed.emit()
	queue_redraw()


func _release() -> void:
	if str(_drag.get("kind", "")) == "phrase" and _drag.moved:
		var p: Dictionary = _drag.p
		if overlaps(p):
			p["start"] = _drag.orig
			Studio.instance.set_status("Blocks can't overlap; moved it back.", true)
	if _drag.get("moved", false):
		sort_all()
		selection_changed.emit()
	_drag = {}
	queue_redraw()


func _right_click(pos: Vector2) -> void:
	var rows := _rows()
	for lane in ["notes", "response"]:
		if (rows[lane] as Rect2).has_point(pos):
			var hit := _note_at(lane, pos.x)
			if not hit.is_empty():
				select(hit[0], lane, hit[1])
				delete_selected()
			return
	if (rows["steps"] as Rect2).has_point(pos):
		var sec: Variant = _section_at(pos.x)
		if sec != null:
			select_item("section", sec)
			delete_selected()
		return
	if (rows["subs"] as Rect2).has_point(pos):
		var sub: Variant = _subtitle_at(pos.x)
		if sub != null:
			select_item("subtitle", sub)
			delete_selected()
		return
	if (rows["phrase"] as Rect2).has_point(pos):
		var p: Variant = phrase_at(x_beat(pos.x))
		if p != null:
			select(p)
			delete_selected()
