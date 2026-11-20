extends Control
## Options: timing calibration, fullscreen, resolution, frame rate, volumes.
## Up/down to choose, left/right to change a setting (Enter also steps it),
## Esc/B to go back. Everything saves as soon as it changes.

const INK := Color("2b1d14")
const PAPER := Color("fffaf0")
const HILITE := Color("ffd34f")
const ROWS := ["calibration", "fullscreen", "resolution", "frame_rate", "Master", "Music", "Effects", "back"]
const VOLUME_NAMES := {"Master": "MASTER VOLUME", "Music": "MUSIC VOLUME", "Effects": "EFFECTS VOLUME"}

var sel := 0
var _cards: Array[PanelContainer] = []
var _labels: Array[Label] = []
var _sfx: AudioStreamPlayer


func _text(row: String) -> String:
	match row:
		"calibration":
			return "TIMING CALIBRATION  (%+d ms)" % roundi(Game.input_offset_ms)
		"fullscreen":
			return "FULLSCREEN    ◀  %s  ▶" % ("ON" if Game.is_fullscreen() else "OFF")
		"resolution":
			var r := Game.resolution
			return "RESOLUTION    ◀  %d × %d  ▶%s" % [r.x, r.y, "   (windowed)" if Game.is_fullscreen() else ""]
		"frame_rate":
			return "FRAME RATE    ◀  %s  ▶" % Game.frame_rate_name(Game.frame_rate)
		"Master", "Music", "Effects":
			var v: int = Game.volume[row]
			return "%s    ◀  %s  %d%%  ▶" % [VOLUME_NAMES[row], "■".repeat(v) + "□".repeat(Game.VOLUME_STEPS - v), v * 10]
		_:
			return "BACK"


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	Game.play_menu_music()
	var bg := ColorRect.new()
	bg.color = Color("2a2f6b")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var title := Label.new()
	title.text = "OPTIONS"
	title.add_theme_font_size_override("font_size", 100)
	title.add_theme_color_override("font_color", HILITE)
	title.add_theme_color_override("font_outline_color", INK)
	title.add_theme_constant_override("outline_size", 24)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.size = Vector2(1920, 160)
	title.position = Vector2(0, 30)
	add_child(title)
	for i in ROWS.size():
		var card := PanelContainer.new()
		var sb := StyleBoxFlat.new()
		sb.bg_color = PAPER
		sb.border_color = INK
		sb.set_border_width_all(6)
		sb.set_corner_radius_all(20)
		sb.shadow_color = Color(INK, 0.45)
		sb.shadow_offset = Vector2(6, 8)
		sb.content_margin_left = 36
		sb.content_margin_right = 36
		sb.content_margin_top = 4
		sb.content_margin_bottom = 8
		card.add_theme_stylebox_override("panel", sb)
		var l := Label.new()
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.add_theme_font_size_override("font_size", 40)
		l.add_theme_color_override("font_color", INK)
		card.add_child(l)
		card.custom_minimum_size = Vector2(1100, 0)
		card.position = Vector2(410, 200 + i * 104 + (20 if ROWS[i] == "back" else 0))
		card.mouse_entered.connect(func() -> void: _select(i))
		card.gui_input.connect(func(e: InputEvent) -> void:
			if e is InputEventMouseButton and e.pressed:
				_select(i)
				if e.button_index == MOUSE_BUTTON_LEFT:
					_change(1, true)
				elif e.button_index == MOUSE_BUTTON_RIGHT:
					_change(-1, true))
		add_child(card)
		_cards.append(card)
		_labels.append(l)
	var help := Label.new()
	help.text = "▲ ▼  choose      ◀ ▶  change      A / Enter  select      B / Esc  back"
	help.add_theme_font_size_override("font_size", 26)
	help.add_theme_color_override("font_color", Color(PAPER, 0.85))
	help.add_theme_color_override("font_outline_color", INK)
	help.add_theme_constant_override("outline_size", 8)
	help.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	help.size = Vector2(1920, 40)
	help.position = Vector2(0, 1030)
	add_child(help)
	_sfx = AudioStreamPlayer.new()
	_sfx.bus = "Effects"
	_sfx.stream = Synth.blip(660.0, 0.05, 0.35)
	add_child(_sfx)
	_refresh()


func _refresh() -> void:
	for i in _cards.size():
		_labels[i].text = _text(ROWS[i])
		(_cards[i].get_theme_stylebox("panel") as StyleBoxFlat).bg_color = HILITE if i == sel else PAPER
		_cards[i].pivot_offset = _cards[i].size * 0.5
		_cards[i].scale = Vector2.ONE * (1.04 if i == sel else 1.0)


func _select(i: int) -> void:
	if i != sel:
		sel = i
		_sfx.play()
	_refresh()


## Change the highlighted setting by one step (dir = +1 / -1). `pressed` is
## Enter / click: it also opens calibration and goes back.
func _change(dir: int, pressed := false) -> void:
	var row: String = ROWS[sel]
	match row:
		"calibration":
			if pressed:
				Game.stop_menu_music()  # the calibration plays its own beat
				Game.open_calibration()
			return
		"back":
			if pressed:
				Game.goto(Game.MENU_SCENE)
			return
		"fullscreen":
			Game.set_fullscreen(not Game.is_fullscreen())
		"resolution":
			var list: Array = Game.RESOLUTIONS
			var i := list.find(Game.resolution)
			Game.set_resolution(list[posmod((i if i >= 0 else 0) + dir, list.size())])
		"frame_rate":
			var list: Array = Game.FRAME_RATES
			var i := list.find(Game.frame_rate)
			Game.set_frame_rate(list[posmod((i if i >= 0 else 0) + dir, list.size())])
		"Master", "Music", "Effects":
			var v: int = Game.volume[row]
			if pressed and v >= Game.VOLUME_STEPS:
				v = -1  # Enter on full volume wraps to mute
			Game.set_volume(row, v + dir)
	_sfx.play()  # a blip at the new volume, so you can hear it
	_refresh()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_echo() and not (event.is_action("ui_left") or event.is_action("ui_right")):
		return
	if not event.is_pressed():
		return
	if event.is_action_pressed("ui_up", true):
		_select(posmod(sel - 1, _cards.size()))
	elif event.is_action_pressed("ui_down", true):
		_select(posmod(sel + 1, _cards.size()))
	elif event.is_action_pressed("ui_left", true):
		_change(-1)
	elif event.is_action_pressed("ui_right", true):
		_change(1)
	elif event.is_action_pressed("ui_accept"):
		_change(1, true)
	elif event.is_action_pressed("ui_cancel"):
		Game.goto(Game.MENU_SCENE)
