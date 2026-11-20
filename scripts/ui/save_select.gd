extends Control
## START: three save slots. A plays a save's story (or starts a NEW GAME, after
## entering a name); X / Delete deletes the highlighted save (with a
## confirmation); B / Esc goes back to the title.

const SLOT_W := 1100.0

var sel := 0
var _cards: Array[PanelContainer] = []
var _confirm: Control
var _busy := false
var _sfx: AudioStreamPlayer


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	Game.play_menu_music()
	PaperUI.background(self)
	var title := PaperUI.title("START", 110)
	title.size = Vector2(1920, 170)
	title.position = Vector2(0, 40)
	add_child(title)
	var help := PaperUI.on_bg("▲ ▼  choose      A / Enter  play      X / Delete  delete save      B / Esc  back", 26)
	help.size = Vector2(1920, 40)
	help.position = Vector2(0, 1020)
	add_child(help)
	_sfx = AudioStreamPlayer.new()
	_sfx.bus = "Effects"
	_sfx.stream = Synth.blip(660.0, 0.05, 0.35)
	add_child(_sfx)
	sel = maxi(Game.active_slot, 0)
	_build_cards()


func _build_cards() -> void:
	for c in _cards:
		c.queue_free()
	_cards.clear()
	for i in Game.SLOT_COUNT:
		var card := PaperUI.card(PaperUI.PAPER, 7, 24, Vector4(46, 14, 46, 18))
		card.custom_minimum_size = Vector2(SLOT_W, 210)
		card.position = Vector2((1920 - SLOT_W) * 0.5, 230 + i * 250)
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 2)
		card.add_child(box)
		box.add_child(PaperUI.label("SAVE %d" % (i + 1), 26, PaperUI.FAINT))
		if Game.slot_used(i):
			var s: Dictionary = Game.saves[i]
			box.add_child(PaperUI.label(str(s.name), 68))
			var cleared: int = s.get("cleared", []).size()
			var best := ""
			var total := 0
			for id: String in s.get("songs", {}):
				total += int(s.songs[id].get("best_score", 0))
			best = "   ·   total best score %d" % total if total > 0 else ""
			box.add_child(PaperUI.label("%d of %d songs cleared%s   ·   last played %s" % [cleared, Game.CAMPAIGN.size(), best,
				PaperUI.pretty_date(str(s.get("last_played", "")))], 26, PaperUI.FAINT))
		else:
			box.add_child(PaperUI.label("NEW GAME", 68, Color(PaperUI.INK, 0.55)))
			box.add_child(PaperUI.label("Empty slot: pick it to start fresh", 26, PaperUI.FAINT))
		var idx := i
		card.mouse_entered.connect(func() -> void: _select(idx))
		card.gui_input.connect(func(e: InputEvent) -> void:
			if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
				_select(idx)
				_pick())
		add_child(card)
		_cards.append(card)
	_refresh()


func _refresh() -> void:
	for i in _cards.size():
		PaperUI.set_card_color(_cards[i], PaperUI.HILITE if i == sel else PaperUI.PAPER)
		_cards[i].pivot_offset = _cards[i].size * 0.5
		_cards[i].scale = Vector2.ONE * (1.04 if i == sel else 1.0)


func _select(i: int) -> void:
	if _busy or i == sel:
		return
	sel = i
	_sfx.play()
	_refresh()


func _pick() -> void:
	if _busy:
		return
	if Game.slot_used(sel):
		_busy = true
		Game.play_story(sel)
		return
	# empty: name it first
	_busy = true
	var ne := NameEntry.new()
	add_child(ne)
	ne.finished.connect(func(n: String) -> void:
		Game.create_slot(sel, n)
		Game.play_story(sel))
	ne.cancelled.connect(func() -> void: _busy = false)


func _ask_delete() -> void:
	if _busy or not Game.slot_used(sel):
		return
	_busy = true
	_confirm = Control.new()
	_confirm.set_anchors_preset(Control.PRESET_FULL_RECT)
	var dim := ColorRect.new()
	dim.color = Color(0.05, 0.05, 0.12, 0.7)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_confirm.add_child(dim)
	var card := PaperUI.card(Color("ffd6d6"), 8, 26, Vector4(60, 26, 60, 30))
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	card.add_child(box)
	box.add_child(PaperUI.label("Delete %s?" % Game.saves[sel].name, 60, PaperUI.INK, HORIZONTAL_ALIGNMENT_CENTER))
	box.add_child(PaperUI.label("Its progress and high scores will be gone for good.", 30, PaperUI.FAINT, HORIZONTAL_ALIGNMENT_CENTER))
	box.add_child(PaperUI.label("A / Enter  delete        B / Esc  keep it", 32, PaperUI.INK, HORIZONTAL_ALIGNMENT_CENTER))
	_confirm.add_child(card)
	add_child(_confirm)
	card.reset_size()
	card.size = card.get_combined_minimum_size()
	card.position = (Vector2(1920, 1080) - card.size) * 0.5


func _close_confirm(delete: bool) -> void:
	if delete:
		Game.delete_slot(sel)
	_confirm.queue_free()
	_confirm = null
	_busy = false
	_build_cards()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_echo() or not event.is_pressed():
		return
	if _confirm:
		if event.is_action_pressed("ui_accept"):
			_close_confirm(true)
		elif event.is_action_pressed("ui_cancel"):
			_close_confirm(false)
		get_viewport().set_input_as_handled()
		return
	if _busy:
		return
	if event.is_action_pressed("ui_up"):
		_select(posmod(sel - 1, Game.SLOT_COUNT))
	elif event.is_action_pressed("ui_down"):
		_select(posmod(sel + 1, Game.SLOT_COUNT))
	elif event.is_action_pressed("menu_delete"):
		_ask_delete()
	elif event.is_action_pressed("ui_accept"):
		_pick()
	elif event.is_action_pressed("ui_cancel"):
		Game.goto(Game.MENU_SCENE)
