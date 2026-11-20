class_name PauseMenu
extends CanvasLayer
## Mid-song pause: RESUME (with a 3-2-1 count back in), RETRY, QUIT TO MENU.
## Pauses the whole scene tree (music, judge, rigs); this menu keeps running.
## Esc / Back or Enter / Start toggles it; the window losing focus opens it.

signal retry_requested
signal quit_requested

const INK := Color("2b1d14")
const PAPER := Color("fffaf0")
const HILITE := Color("ffd34f")
const OPTIONS := ["RESUME", "RETRY", "QUIT TO MENU"]

var is_open := false
var sel := 0
var _root: Control
var _cards: Array[PanelContainer] = []
var _count: Label
var _counting := false
var _sfx: AudioStreamPlayer


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 20
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	var dim := ColorRect.new()
	dim.color = Color(0.05, 0.05, 0.12, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(dim)
	var title := _label("PAUSED", 120, HILITE)
	title.size = Vector2(1920, 180)
	title.position = Vector2(0, 170)
	_root.add_child(title)
	for i in OPTIONS.size():
		var card := PanelContainer.new()
		var sb := StyleBoxFlat.new()
		sb.border_color = INK
		sb.set_border_width_all(7)
		sb.set_corner_radius_all(24)
		sb.shadow_color = Color(INK, 0.45)
		sb.shadow_offset = Vector2(8, 10)
		sb.content_margin_top = 8
		sb.content_margin_bottom = 12
		card.add_theme_stylebox_override("panel", sb)
		var l := _label(OPTIONS[i], 56, INK)
		l.remove_theme_color_override("font_outline_color")
		l.add_theme_constant_override("outline_size", 0)
		card.add_child(l)
		card.custom_minimum_size = Vector2(700, 0)
		card.position = Vector2(610, 430 + i * 150)
		card.mouse_entered.connect(func() -> void: _select(i))
		card.gui_input.connect(func(e: InputEvent) -> void:
			if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
				_select(i)
				_confirm())
		_root.add_child(card)
		_cards.append(card)
	_count = _label("", 220, HILITE)
	_count.size = Vector2(1920, 400)
	_count.position = Vector2(0, 340)
	_count.pivot_offset = Vector2(960, 200)
	add_child(_count)
	_sfx = AudioStreamPlayer.new()
	_sfx.bus = "Effects"
	_sfx.stream = Synth.blip(660.0, 0.05, 0.35)
	_sfx.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_sfx)
	_root.hide()


func _label(text: String, size: int, col: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", INK)
	l.add_theme_constant_override("outline_size", maxi(8, size / 5))
	return l


func open() -> void:
	if is_open:
		return
	is_open = true
	_counting = false
	_count.text = ""
	get_tree().paused = true
	sel = 0
	_root.show()
	_refresh()


func _refresh() -> void:
	for i in _cards.size():
		var sb := _cards[i].get_theme_stylebox("panel") as StyleBoxFlat
		sb.bg_color = HILITE if i == sel else PAPER
		_cards[i].pivot_offset = _cards[i].size * 0.5
		_cards[i].scale = Vector2.ONE * (1.08 if i == sel else 1.0)


func _select(i: int) -> void:
	if _counting:
		return
	if i != sel:
		sel = i
		_sfx.play()
	_refresh()


func _confirm() -> void:
	if _counting:
		return
	match OPTIONS[sel]:
		"RESUME":
			_resume()
		"RETRY":
			_close()
			retry_requested.emit()
		"QUIT TO MENU":
			_close()
			quit_requested.emit()


## Count back in (3, 2, 1) while still paused, then let the song run.
func _resume() -> void:
	_counting = true
	_root.hide()
	for n in ["3", "2", "1"]:
		_count.text = n
		_count.scale = Vector2.ONE * 1.4
		var t := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		t.tween_property(_count, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_sfx.play()
		await get_tree().create_timer(0.5, true).timeout
	_count.text = ""
	_close()


func _close() -> void:
	is_open = false
	_counting = false
	_root.hide()
	get_tree().paused = false


func _unhandled_input(event: InputEvent) -> void:
	if not is_open or _counting or event.is_echo() or not event.is_pressed():
		return
	if event.is_action_pressed("skip") or event.is_action_pressed("ui_cancel"):
		_resume()
	elif event.is_action_pressed("ui_up"):
		_select(posmod(sel - 1, _cards.size()))
	elif event.is_action_pressed("ui_down"):
		_select(posmod(sel + 1, _cards.size()))
	elif event.is_action_pressed("ui_accept") or event.is_action_pressed("start"):
		_confirm()
	get_viewport().set_input_as_handled()
