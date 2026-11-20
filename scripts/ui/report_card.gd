class_name ReportCard
extends Control
## The results screen as a school report card: an overall letter grade circled
## in red ink, a grade per lesson plus Freestyle and Timing, the run's stats,
## and the teacher's remarks.

const INK := Color("2b1d14")
const PAPER := Color("fbf6e6")
const RED := Color("d23c3c")
const FAINT := Color("7a6a5a")
const RULE := Color("bcd6ea")

## Line accuracy needed for each grade (S also needs half the song in Dope).
const GRADES := [["S", 0.95], ["A", 0.90], ["B", 0.80], ["C", 0.70], ["D", 0.55]]
## Timing consistency (spread of your hits, ms) for each grade.
const TIMING_GRADES := [["S", 20.0], ["A", 30.0], ["B", 40.0], ["C", 55.0], ["D", 70.0]]

var report: Dictionary
var _score_label: Label
var _stamp: Control


# --- Grading ---------------------------------------------------------------------

static func letter(acc: float, dope_frac := 0.0) -> String:
	for g: Array in GRADES:
		if acc >= g[1]:
			if g[0] == "S" and dope_frac < 0.5:
				return "A"
			return g[0]
	return "F"


## Everything the card shows, worked out from the judge's play log.
static func compute(judge: Judge, chart: Chart, level: Level, failed: bool) -> Dictionary:
	var sections: Array = chart.sections
	var lessons: Array = []  # [{title, accs[], dope}]
	if sections.is_empty():
		lessons.append({"title": "The Song", "beat": -INF, "accs": [], "dope": 0})
	for s: Chart.Section in sections:
		lessons.append({"title": s.title, "beat": s.beat, "accs": [], "dope": 0})
	var all_accs: Array = []
	var dope_lines := 0
	var freestyles := 0
	var offsets: Array[float] = []
	for e: Dictionary in judge.play_log:
		if e.type == "line":
			var b: float = e.your_half[0]
			var k := 0
			for i in lessons.size():
				if b >= float(lessons[i].beat):
					k = i
			lessons[k].accs.append(float(e.accuracy))
			all_accs.append(float(e.accuracy))
			if e.mode_before == "DOPE":
				dope_lines += 1
				lessons[k].dope += 1
			freestyles += int(e.freestyle_on_beat)
		elif e.type == "press" and e.result == "note" and e.btn == e.note_btn:
			offsets.append(float(e.off_ms))
	var mean := func(a: Array) -> float:
		var t := 0.0
		for v in a:
			t += float(v)
		return t / maxf(1.0, a.size())
	var acc: float = mean.call(all_accs)
	var lines := maxi(1, all_accs.size())
	var dope_frac := float(dope_lines) / lines

	var subjects: Array = []
	for l: Dictionary in lessons:
		if l.accs.is_empty():
			continue
		var la: float = mean.call(l.accs)
		subjects.append({"name": str(l.title), "pct": la, "grade": letter(la, float(l.dope) / l.accs.size())})
	var fs_grade := "—"
	if dope_frac >= 0.6: fs_grade = "S"
	elif dope_frac >= 0.4: fs_grade = "A"
	elif dope_frac >= 0.25: fs_grade = "B"
	elif dope_frac >= 0.1: fs_grade = "C"
	elif dope_lines > 0 or freestyles > 0: fs_grade = "D"
	subjects.append({"name": "Freestyle", "pct": dope_frac, "grade": fs_grade, "pct_label": "%d%% Dope" % roundi(dope_frac * 100.0)})
	var avg_off: float = mean.call(offsets)
	var spread := 0.0
	for o in offsets:
		spread += (o - avg_off) * (o - avg_off)
	spread = sqrt(spread / maxf(1.0, offsets.size()))
	var t_grade := "—"
	if offsets.size() >= 4:
		t_grade = "F"
		for g: Array in TIMING_GRADES:
			if spread <= g[1]:
				t_grade = g[0]
				break
	subjects.append({"name": "Timing", "pct": -1.0, "grade": t_grade, "pct_label": "±%d ms" % roundi(spread) if offsets.size() >= 4 else ""})

	var overall := "F" if failed else letter(acc, dope_frac)
	var c: Dictionary = judge.counts
	var teacher: Dictionary = level.character("teacher")
	var player: Dictionary = level.character("player")
	return {
		"title": level.get_title(), "student": str(player.get("name", "Hop")), "teacher": str(teacher.get("name", "Teacher")),
		"failed": failed, "grade": overall, "accuracy": acc, "score": judge.score, "max_combo": judge.max_combo,
		"counts": c, "freestyles": freestyles, "dope_lines": dope_lines, "lines": all_accs.size(),
		"mode": Judge.RANK_NAMES[judge.rank], "mode_color": Judge.RANK_COLORS[judge.rank],
		"avg_offset": avg_off, "offsets": offsets.size(), "subjects": subjects,
		"remarks": _remarks(overall, failed, avg_off, offsets.size(), dope_lines, freestyles),
	}


static func _remarks(grade: String, failed: bool, avg_off: float, n: int, dope_lines: int, freestyles: int) -> String:
	var r := ""
	if failed:
		r = "We'll call that... a warm-up. Shake it off and run it back."
	else:
		match grade:
			"S": r = "Outstanding. You don't clean floors, you make 'em shine. Take tomorrow off. (Kidding.)"
			"A": r = "Sharp work, rookie. Keep that flow up and you're a natural."
			"B": r = "Not bad at all! Tighten up the timing and you'll be top of the class."
			"C": r = "You got through it. Run those lessons again and they'll stick."
			"D": r = "I've seen mops with better rhythm. Again, from the top."
			_: r = "Rough night. Breathe, listen to the beat, and try again."
	if not failed and dope_lines == 0 and grade in ["A", "B"]:
		r += " Throw in some freestyle next time!" if freestyles == 0 else " A little more freestyle and you'll go Dope."
	if n >= 10 and absf(avg_off) >= 25.0:
		r += "\nP.S. You're %s by about %d ms. Try Timing Calibration in Options." % ["rushing" if avg_off < 0 else "dragging", roundi(absf(avg_off))]
	return r


# --- Layout ----------------------------------------------------------------------

func build(data: Dictionary) -> void:
	report = data
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var card := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = PAPER
	sb.border_color = INK
	sb.set_border_width_all(8)
	sb.set_corner_radius_all(18)
	sb.shadow_color = Color(INK, 0.45)
	sb.shadow_offset = Vector2(12, 14)
	sb.content_margin_left = 56
	sb.content_margin_right = 56
	sb.content_margin_top = 20
	sb.content_margin_bottom = 18
	card.add_theme_stylebox_override("panel", sb)
	card.custom_minimum_size = Vector2(1180, 0)
	add_child(card)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	card.add_child(box)

	box.add_child(_l("REPORT CARD", 62, INK))
	box.add_child(_l(str(data.title), 36, INK))
	box.add_child(_l("Student: %s          Teacher: %s" % [data.student, data.teacher], 26, FAINT))
	box.add_child(_rule())

	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 60)
	box.add_child(cols)

	# Subjects
	var subj := VBoxContainer.new()
	subj.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	subj.add_theme_constant_override("separation", 6)
	cols.add_child(subj)
	var head := HBoxContainer.new()
	head.add_child(_l("SUBJECT", 26, FAINT, HORIZONTAL_ALIGNMENT_LEFT, true))
	head.add_child(_l("GRADE", 26, FAINT))
	subj.add_child(head)
	for s: Dictionary in data.subjects:
		var row := HBoxContainer.new()
		row.add_child(_l(str(s.name), 32, INK, HORIZONTAL_ALIGNMENT_LEFT, true))
		var pct := str(s.get("pct_label", "%d%%" % roundi(float(s.pct) * 100.0)))
		var pl := _l(pct, 24, FAINT, HORIZONTAL_ALIGNMENT_RIGHT)
		pl.custom_minimum_size.x = 150
		row.add_child(pl)
		var g := _l(str(s.grade), 46, RED)
		g.custom_minimum_size.x = 110
		row.add_child(g)
		subj.add_child(row)
		subj.add_child(_rule(RULE, 3))

	# Stats
	var stats := GridContainer.new()
	stats.columns = 2
	stats.add_theme_constant_override("h_separation", 26)
	stats.add_theme_constant_override("v_separation", 4)
	cols.add_child(stats)
	var c: Dictionary = data.counts
	var rows := [
		["Score", "0"],
		["Accuracy", "%d%%" % roundi(float(data.accuracy) * 100.0)],
		["Perfect", str(int(c.get("perfect", 0)))],
		["Great", str(int(c.get("great", 0)))],
		["OK", str(int(c.get("ok", 0)))],
		["Sloppy", str(int(c.get("sloppy", 0)))],
		["Wrong", str(int(c.get("wrong", 0)))],
		["Miss", str(int(c.get("miss", 0)))],
		["Best combo", str(int(data.max_combo))],
		["Freestyles", "%d on the beat" % int(data.freestyles)],
		["Lines in Dope", "%d of %d" % [int(data.dope_lines), int(data.lines)]],
		["Final mode", str(data.mode)],
		["Avg. timing", _timing_text(float(data.avg_offset), int(data.offsets))],
	]
	for r: Array in rows:
		stats.add_child(_l(str(r[0]), 26, FAINT, HORIZONTAL_ALIGNMENT_LEFT))
		var col := INK
		if r[0] in ["Perfect", "Great", "OK", "Sloppy", "Wrong", "Miss"]:
			col = Judge.GRADE_COLORS[str(r[0]).to_lower()]
		elif r[0] == "Final mode":
			col = data.mode_color
		var v := _l(str(r[1]), 28, col, HORIZONTAL_ALIGNMENT_RIGHT)
		stats.add_child(v)
		if r[0] == "Score":
			_score_label = v

	box.add_child(_rule())
	box.add_child(_l("Teacher's remarks:", 26, FAINT, HORIZONTAL_ALIGNMENT_LEFT))
	var rem := _l(str(data.remarks), 30, INK, HORIZONTAL_ALIGNMENT_LEFT)
	rem.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rem.custom_minimum_size.x = 1060
	box.add_child(rem)
	box.add_child(_l("— %s" % data.teacher, 30, INK, HORIZONTAL_ALIGNMENT_RIGHT))
	var prompt := _l("[ press any button to try again ]" if data.failed else "[ press any button ]", 24, Color(INK, 0.55))
	box.add_child(prompt)

	card.reset_size()
	size = card.get_combined_minimum_size()
	card.size = size
	pivot_offset = size * 0.5

	# the overall grade, circled in red ink
	_stamp = Control.new()
	_stamp.size = Vector2(250, 250)
	_stamp.pivot_offset = Vector2(125, 125)
	_stamp.position = Vector2(size.x - 270, -10)
	_stamp.draw.connect(func() -> void:
		_stamp.draw_arc(Vector2(125, 125), 108, 0.0, TAU, 64, Color(RED, 0.9), 12.0, true)
		_stamp.draw_arc(Vector2(128, 121), 100, 0.3, TAU - 0.6, 48, Color(RED, 0.45), 5.0, true))
	var gl := _l(str(data.grade), 190, RED)
	gl.size = Vector2(250, 250)
	gl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_stamp.add_child(gl)
	_stamp.rotation_degrees = -10.0
	_stamp.scale = Vector2.ONE * 2.5
	_stamp.modulate.a = 0.0
	add_child(_stamp)

	var pt := create_tween().set_loops()
	pt.tween_property(prompt, "modulate:a", 0.3, 0.5)
	pt.tween_property(prompt, "modulate:a", 1.0, 0.5)


func _timing_text(avg: float, n: int) -> String:
	if n < 4:
		return "—"
	if absf(avg) < 8.0:
		return "right on the beat"
	return "%d ms %s" % [roundi(absf(avg)), "early" if avg < 0 else "late"]


## Swing the card in, count the score up, then stamp the grade.
func play_in(home: Vector2) -> void:
	position = home + Vector2(0, -1100)
	rotation_degrees = -10.0
	var t := create_tween()
	t.tween_property(self, "position", home, 0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(self, "rotation_degrees", -1.5, 0.7).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	t.tween_method(func(v: float) -> void: _score_label.text = str(roundi(v)), 0.0, float(report.score), 0.9) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.tween_property(_stamp, "modulate:a", 1.0, 0.04)
	t.parallel().tween_property(_stamp, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _l(text: String, size: int, col: Color, align := HORIZONTAL_ALIGNMENT_CENTER, expand := false) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = align
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	if expand:
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


func _rule(col := INK, h := 4) -> ColorRect:
	var r := ColorRect.new()
	r.color = col
	r.custom_minimum_size = Vector2(0, h)
	return r
