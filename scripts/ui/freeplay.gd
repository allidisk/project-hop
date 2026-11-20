extends Control
## FREEPLAY: every song, each with its teacher's portrait and best score.
## A opens the song's details (high scores from every save, your stats, PLAY);
## Y / Tab switches which save you're playing as; B / Esc goes back.

const ROW_W := 1300.0
const ROW_H := 190.0

var sel := 0
var levels: Array[Level] = []
var _rows: Array[PanelContainer] = []
var _portraits: Array[TextureRect] = []
var _who: Label
var _details: Control
var _sfx: AudioStreamPlayer
var _busy := false


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	Game.play_menu_music()
	PaperUI.background(self)
	var title := PaperUI.title("FREEPLAY", 100)
	title.size = Vector2(1920, 150)
	title.position = Vector2(0, 24)
	add_child(title)
	_who = PaperUI.on_bg("", 30)
	_who.size = Vector2(1920, 40)
	_who.position = Vector2(0, 168)
	add_child(_who)
	var help := PaperUI.on_bg("▲ ▼  choose      A / Enter  details      Y / Tab  switch save      B / Esc  back", 26)
	help.size = Vector2(1920, 40)
	help.position = Vector2(0, 1020)
	add_child(help)
	_sfx = AudioStreamPlayer.new()
	_sfx.bus = "Effects"
	_sfx.stream = Synth.blip(660.0, 0.05, 0.35)
	add_child(_sfx)
	# story songs first (in order), then any others
	var paths: Array[String] = []
	for p: String in Game.CAMPAIGN:
		paths.append(p)
	for p in Game.list_levels():
		if not p in paths:
			paths.append(p)
	for p in paths:
		var l := Level.load_dir(p)
		if l:
			levels.append(l)
	_build_rows()
	_update_who()
	_load_portraits()


func _build_rows() -> void:
	for i in levels.size():
		var l := levels[i]
		var card := PaperUI.card(PaperUI.PAPER, 7, 22, Vector4(20, 10, 36, 10))
		card.custom_minimum_size = Vector2(ROW_W, ROW_H)
		card.position = Vector2((1920 - ROW_W) * 0.5, 230 + i * (ROW_H + 24))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 28)
		card.add_child(row)
		var pic := TextureRect.new()
		pic.custom_minimum_size = Vector2(140, 170)
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		row.add_child(pic)
		_portraits.append(pic)
		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_child(info)
		info.add_child(PaperUI.label(l.get_title(), 56))
		var teacher: String = str(l.character("teacher").get("name", "?"))
		var story := " · story" if l.dir in Game.CAMPAIGN else ""
		info.add_child(PaperUI.label("with %s   ·   %d BPM%s" % [teacher, roundi(l.chart.bpm), story], 26, PaperUI.FAINT))
		var scores := Game.song_scores(l.get_id())
		var best := VBoxContainer.new()
		best.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_child(best)
		if scores.is_empty():
			best.add_child(PaperUI.label("no scores yet", 28, PaperUI.FAINT, HORIZONTAL_ALIGNMENT_RIGHT))
		else:
			var top: Dictionary = scores[0]
			best.add_child(PaperUI.label("BEST  %d" % int(top.stats.best_score), 40, PaperUI.INK, HORIZONTAL_ALIGNMENT_RIGHT))
			var g := str(top.stats.best_grade)
			best.add_child(PaperUI.label("%s   by %s" % [("grade " + g) if not g.is_empty() else "not cleared", top.name], 26,
				PaperUI.grade_color(g), HORIZONTAL_ALIGNMENT_RIGHT))
		var idx := i
		card.mouse_entered.connect(func() -> void: _select(idx))
		card.gui_input.connect(func(e: InputEvent) -> void:
			if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
				_select(idx)
				_open_details())
		add_child(card)
		_rows.append(card)
	_refresh()


func _load_portraits() -> void:
	for i in levels.size():
		var tex: Texture2D = await TeacherPortraits.of(levels[i], self)
		if is_instance_valid(_portraits[i]):
			_portraits[i].texture = tex


func _refresh() -> void:
	for i in _rows.size():
		PaperUI.set_card_color(_rows[i], PaperUI.HILITE if i == sel else PaperUI.PAPER)
		_rows[i].pivot_offset = _rows[i].size * 0.5
		_rows[i].scale = Vector2.ONE * (1.03 if i == sel else 1.0)


func _update_who() -> void:
	if Game.active_slot >= 0:
		_who.text = "Playing as %s   (Y / Tab to switch)" % Game.active_name()
	elif Game.has_progress():
		_who.text = "Playing as GUEST: scores won't be kept   (Y / Tab to pick a save)"
	else:
		_who.text = "No saves yet: scores won't be kept (make one from START)"


func _switch_save() -> void:
	# cycle through the saves that exist, then GUEST
	var order: Array[int] = []
	for i in Game.SLOT_COUNT:
		if Game.slot_used(i):
			order.append(i)
	if order.is_empty():
		return
	order.append(-1)
	var at := order.find(Game.active_slot)
	Game.set_active(order[(at + 1) % order.size()])
	_sfx.play()
	_update_who()
	if _details:
		_close_details()
		_open_details()


func _select(i: int) -> void:
	if _busy or _details or i == sel:
		return
	sel = i
	_sfx.play()
	_refresh()


# --- Details ----------------------------------------------------------------------

func _open_details() -> void:
	if levels.is_empty() or _busy:
		return
	var l := levels[sel]
	_details = Control.new()
	_details.set_anchors_preset(Control.PRESET_FULL_RECT)
	var dim := ColorRect.new()
	dim.color = Color(0.05, 0.05, 0.12, 0.65)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_details.add_child(dim)
	var card := PaperUI.card(PaperUI.PAPER, 8, 26, Vector4(40, 26, 50, 26))
	card.custom_minimum_size = Vector2(1640, 900)
	card.position = Vector2(140, 80)
	_details.add_child(card)
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 40)
	card.add_child(cols)

	# left: the teacher
	var left := VBoxContainer.new()
	left.custom_minimum_size.x = 420
	cols.add_child(left)
	var pic := TextureRect.new()
	pic.custom_minimum_size = Vector2(420, 510)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.texture = _portraits[sel].texture
	left.add_child(pic)
	var teacher: String = str(l.character("teacher").get("name", "?"))
	left.add_child(PaperUI.label("Teacher: %s" % teacher, 32, PaperUI.INK, HORIZONTAL_ALIGNMENT_CENTER))
	left.add_child(PaperUI.label("%d BPM   ·   %d lines" % [roundi(l.chart.bpm), _line_count(l)], 26, PaperUI.FAINT, HORIZONTAL_ALIGNMENT_CENTER))

	# right: scores and stats
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 8)
	cols.add_child(right)
	right.add_child(PaperUI.label(l.get_title(), 64))
	right.add_child(_rule())
	right.add_child(PaperUI.label("HIGH SCORES", 30, PaperUI.FAINT))
	var table := GridContainer.new()
	table.columns = 5
	table.add_theme_constant_override("h_separation", 34)
	table.add_theme_constant_override("v_separation", 4)
	right.add_child(table)
	for h in ["", "SAVE", "SCORE", "GRADE", "ACCURACY"]:
		table.add_child(PaperUI.label(h, 22, PaperUI.FAINT))
	var scores := Game.song_scores(l.get_id())
	if scores.is_empty():
		right.add_child(PaperUI.label("No scores yet. Be the first!", 30, PaperUI.FAINT))
	for k in scores.size():
		var e: Dictionary = scores[k]
		var me: bool = e.slot == Game.active_slot
		var col := PaperUI.INK if not me else Color("1f5fbf")
		table.add_child(PaperUI.label("%d." % (k + 1), 34, col))
		table.add_child(PaperUI.label(str(e.name) + ("  (you)" if me else ""), 34, col))
		table.add_child(PaperUI.label(str(int(e.stats.best_score)), 34, col))
		var g := str(e.stats.best_grade)
		table.add_child(PaperUI.label(g if not g.is_empty() else "—", 38, PaperUI.grade_color(g)))
		table.add_child(PaperUI.label("%d%%" % roundi(float(e.stats.best_accuracy) * 100.0), 34, col))
	right.add_child(_rule())
	var mine: Dictionary = Game.active_save().get("songs", {}).get(l.get_id(), {})
	right.add_child(PaperUI.label("YOUR STATS  (%s)" % Game.active_name(), 30, PaperUI.FAINT))
	if Game.active_slot < 0:
		right.add_child(PaperUI.label("Playing as a guest: pick a save with Y / Tab to keep scores.", 28, PaperUI.FAINT))
	elif mine.is_empty():
		right.add_child(PaperUI.label("You haven't played this one yet.", 30, PaperUI.FAINT))
	else:
		var stats := GridContainer.new()
		stats.columns = 4
		stats.add_theme_constant_override("h_separation", 30)
		stats.add_theme_constant_override("v_separation", 4)
		right.add_child(stats)
		var g := str(mine.best_grade)
		for pair in [["Best score", str(int(mine.best_score))], ["Best grade", g if not g.is_empty() else "—"],
				["Best accuracy", "%d%%" % roundi(float(mine.best_accuracy) * 100.0)], ["Best combo", str(int(mine.best_combo))],
				["Plays", str(int(mine.plays))], ["Clears", str(int(mine.clears))],
				["Most lines in Dope", str(int(mine.best_dope_lines))], ["Total perfects", str(int(mine.perfects))],
				["Best set on", PaperUI.pretty_date(str(mine.get("best_date", "")))], ["Last played", PaperUI.pretty_date(str(mine.last_played))]]:
			stats.add_child(PaperUI.label(pair[0], 26, PaperUI.FAINT))
			var v := PaperUI.label(pair[1], 30, PaperUI.grade_color(g) if pair[0] == "Best grade" else PaperUI.INK)
			stats.add_child(v)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(spacer)
	var play := PaperUI.card(PaperUI.HILITE, 7, 22, Vector4(60, 6, 60, 10))
	play.size_flags_horizontal = Control.SIZE_SHRINK_END
	play.add_child(PaperUI.label("▶  PLAY", 52, PaperUI.INK, HORIZONTAL_ALIGNMENT_CENTER))
	play.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			_play())
	right.add_child(play)
	right.add_child(PaperUI.label("A / Enter  play      Y / Tab  switch save      B / Esc  back", 24, PaperUI.FAINT, HORIZONTAL_ALIGNMENT_RIGHT))
	add_child(_details)
	card.pivot_offset = card.custom_minimum_size * 0.5
	card.scale = Vector2.ONE * 0.9
	card.modulate.a = 0.0
	var t := create_tween().set_parallel(true)
	t.tween_property(card, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(card, "modulate:a", 1.0, 0.12)
	_sfx.play()


func _line_count(l: Level) -> int:
	var n := 0
	for p in l.chart.phrases:
		if not p.solo:
			n += 1
	return n


func _rule() -> ColorRect:
	var r := ColorRect.new()
	r.color = PaperUI.INK
	r.custom_minimum_size = Vector2(0, 4)
	return r


func _close_details() -> void:
	if _details:
		_details.queue_free()
		_details = null


func _play() -> void:
	if _busy:
		return
	_busy = true
	Game.play_level(levels[sel], "freeplay")


func _unhandled_input(event: InputEvent) -> void:
	if event.is_echo() or not event.is_pressed() or _busy:
		return
	if event.is_action_pressed("menu_switch"):
		_switch_save()
		return
	if _details:
		if event.is_action_pressed("ui_accept"):
			_play()
		elif event.is_action_pressed("ui_cancel"):
			_close_details()
			_sfx.play()
		return
	if event.is_action_pressed("ui_up"):
		_select(posmod(sel - 1, maxi(1, levels.size())))
	elif event.is_action_pressed("ui_down"):
		_select(posmod(sel + 1, maxi(1, levels.size())))
	elif event.is_action_pressed("ui_accept"):
		_open_details()
	elif event.is_action_pressed("ui_cancel"):
		Game.goto(Game.MENU_SCENE)
