extends Control
## Plays a cutscene: portraits + a typewriter dialogue box whose text
## "speaks" in each character's vowel babble voice.
##
## Cutscene data: {"bg": "#hex" or image path, "steps": [...]}
##   {"say": "kiki", "text": "Hi! [wave]bbcode[/wave] works.", "emotion": "happy", "side": "left", "speed": 1.0}
##   {"enter": "hop", "side": "right", "emotion": "sad"}    {"exit": "kiki"}
##   {"wait": 0.5}                                           {"bg": "#ffcc88"} or {"bg": "path.png"}
## Characters: the level's "characters" dict (name, color, cps, voice, portraits...).
##
## In the game this scene autostarts with Game.cutscene_data. Hop Studio
## instead sets autostart = false and calls play() for previews.
## Controls: south/east/start = advance (first press finishes the line),
## hold skip (Back/Select, Esc) to skip the whole scene.

signal finished

const INK := Color("2b1d14")
const PAPER := Color("fffaf0")
const SKIP_HOLD_SEC := 0.8

var autostart := true
var accept_input := true

var _chars := {}
var _data := {}
var _steps: Array = []
var _i := -1
var _portraits := {}
var _voices := {}
var _voice_players := {}

var _speaker := ""
var _typing := false
var _reveal := 0.0
var _cps := 40.0
var _pause := 0.0
var _wait := 0.0
var _letters := 0
var _parsed := ""
var _skip_hold := 0.0
var _done := false

var _bg_color: ColorRect
var _bg_tex: TextureRect
var _portrait_layer: Control
var _box: Panel
var _text: RichTextLabel
var _plate: PanelContainer
var _plate_label: Label
var _arrow: Control
var _skip_label: Label


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build_ui()
	if autostart:
		if Game.level == null:
			Game.level = Level.load_dir(Game.DEFAULT_LEVEL)
			Game.cutscene_data = Game.level.cutscenes.get("intro", {})
		finished.connect(Game.advance, CONNECT_ONE_SHOT)
		play(Game.cutscene_data, Game.level.characters)


func play(data: Dictionary, characters: Dictionary, from_step := 0) -> void:
	for p: Node in _portraits.values():
		p.queue_free()
	for ap: Node in _voice_players.values():
		ap.queue_free()
	_portraits.clear()
	_voices.clear()
	_voice_players.clear()
	_data = data
	_chars = characters
	_steps = data.get("steps", [])
	_i = from_step - 1
	_done = false
	_speaker = ""
	_typing = false
	_wait = 0.0
	_box.visible = false
	_plate.visible = false
	_skip_label.visible = accept_input
	_text.text = ""
	_set_bg(str(data.get("bg", "#f4d9a6")))
	_next()


func advance() -> void:
	if _done or _wait > 0.0:
		return
	if _typing:
		_finish_line()
	else:
		_next()


# --- UI -----------------------------------------------------------------

func _build_ui() -> void:
	_bg_color = ColorRect.new()
	_bg_color.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_bg_color)
	_bg_tex = TextureRect.new()
	_bg_tex.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bg_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bg_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	add_child(_bg_tex)

	_portrait_layer = Control.new()
	_portrait_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_portrait_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_portrait_layer)

	_box = Panel.new()
	_box.position = Vector2(150, 770)
	_box.size = Vector2(1620, 270)
	_box.add_theme_stylebox_override("panel", _paper_style(PAPER, 34))
	add_child(_box)

	_text = RichTextLabel.new()
	_text.bbcode_enabled = true
	_text.scroll_active = false
	_text.position = Vector2(70, 58)
	_text.size = _box.size - Vector2(150, 90)
	_text.add_theme_font_size_override("normal_font_size", 46)
	_text.add_theme_font_size_override("bold_font_size", 46)
	_text.add_theme_color_override("default_color", INK)
	_text.add_theme_constant_override("line_separation", 10)
	_box.add_child(_text)

	_plate = PanelContainer.new()
	_plate.position = Vector2(220, 712)
	_plate.rotation_degrees = -2.5
	_plate_label = Label.new()
	_plate_label.add_theme_font_size_override("font_size", 44)
	_plate_label.add_theme_color_override("font_color", Color.WHITE)
	_plate_label.add_theme_color_override("font_outline_color", INK)
	_plate_label.add_theme_constant_override("outline_size", 10)
	_plate.add_child(_plate_label)
	add_child(_plate)

	_arrow = Control.new()
	_arrow.position = _box.position + Vector2(_box.size.x - 80, _box.size.y - 60)
	_arrow.draw.connect(_draw_arrow)
	add_child(_arrow)

	_skip_label = Label.new()
	_skip_label.position = Vector2(1500, 24)
	_skip_label.size = Vector2(390, 50)
	_skip_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_skip_label.add_theme_font_size_override("font_size", 28)
	_skip_label.add_theme_color_override("font_color", Color.WHITE)
	_skip_label.add_theme_color_override("font_outline_color", INK)
	_skip_label.add_theme_constant_override("outline_size", 8)
	_skip_label.text = "hold Back / Esc to skip"
	_skip_label.modulate.a = 0.6
	add_child(_skip_label)


func _paper_style(fill: Color, radius: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = fill
	sb.border_color = INK
	sb.set_border_width_all(6)
	sb.set_corner_radius_all(radius)
	sb.shadow_color = Color(INK, 0.35)
	sb.shadow_offset = Vector2(8, 10)
	sb.content_margin_left = 28
	sb.content_margin_right = 28
	sb.content_margin_top = 6
	sb.content_margin_bottom = 8
	return sb


func _draw_arrow() -> void:
	if _typing or _done or _speaker.is_empty():
		return
	var y := sin(Time.get_ticks_msec() / 140.0) * 6.0
	var pts := PackedVector2Array([Vector2(-22, -14 + y), Vector2(22, -14 + y), Vector2(0, 16 + y)])
	_arrow.draw_colored_polygon(pts, INK)


func _set_bg(v: String) -> void:
	if v.begins_with("#") or v.is_empty():
		_bg_tex.texture = null
		_bg_color.color = Color.from_string(v, Color("f4d9a6"))
	else:
		_bg_tex.texture = AssetLoader.texture(v)


# --- Characters ---------------------------------------------------------

func _char_def(id: String) -> Dictionary:
	return _chars.get(id, {"name": id})


func _portrait(id: String, side := "") -> Portrait:
	if _portraits.has(id):
		return _portraits[id]
	var def := _char_def(id)
	var ph: Dictionary = def.get("placeholder", {})
	var tex: Dictionary = PlaceholderArt.portraits(
		Color.from_string(str(ph.get("outfit", "#888888")), Color.GRAY),
		Color.from_string(str(ph.get("skin", "#ffd29c")), Color.BISQUE))
	var portraits: Dictionary = def.get("portraits", {})
	for emotion: String in portraits:
		var t := AssetLoader.texture(str(portraits[emotion]))
		if t:
			tex[emotion] = t
	var p := Portrait.new()
	var on_side := side if not side.is_empty() else str(def.get("side", "left"))
	var rig_id := str(def.get("rig", ""))
	if portraits.is_empty() and RigBuilder.exists(rig_id):
		p.setup_rig(id, rig_id, on_side)  # no drawn portraits yet: use the live rig
	else:
		p.setup(id, tex, on_side, bool(def.get("flip_on_right", true)))
	_portrait_layer.add_child(p)
	_portraits[id] = p

	var vd: Dictionary = def.get("voice", {})
	var voice := Voice.new(float(vd.get("pitch", 220.0)), float(vd.get("length", 0.075)))
	var vc: Variant = vd.get("clips")
	if vc is String and not (vc as String).is_empty():
		voice.load_clips(vc)
	elif vc is Dictionary:
		for v: String in vc:
			var st := AssetLoader.audio(str(vc[v]))
			if st:
				voice.clips[v] = st
	_voices[id] = voice
	var ap := AudioStreamPlayer.new()
	ap.bus = "Effects"
	ap.max_polyphony = int(vd.get("overlap", 2))  # how many blips may ring at once
	ap.volume_db = float(vd.get("volume_db", -4.0))
	add_child(ap)
	_voice_players[id] = ap
	return p


# --- Flow -----------------------------------------------------------------

func _next() -> void:
	while not _done:
		_i += 1
		if _i >= _steps.size():
			_finish()
			return
		var s: Dictionary = _steps[_i]
		if s.has("say"):
			_say(s)
			return
		elif s.has("enter"):
			var p := _portrait(str(s["enter"]), str(s.get("side", "")))
			if s.has("emotion"):
				p.set_emotion(str(s["emotion"]))
			p.enter()
		elif s.has("exit"):
			if _portraits.has(s["exit"]):
				_portraits[s["exit"]].exit()
		elif s.has("bg"):
			_set_bg(str(s["bg"]))
		elif s.has("wait"):
			_wait = float(s["wait"])
			return


func _say(s: Dictionary) -> void:
	_speaker = str(s["say"])
	var def := _char_def(_speaker)
	var p := _portrait(_speaker, str(s.get("side", "")))
	p.enter()
	if s.has("emotion"):
		p.set_emotion(str(s["emotion"]))
		p.pop()
	for id: String in _portraits:
		_portraits[id].set_active(id == _speaker)

	_plate_label.text = str(def.get("name", _speaker))
	_plate.add_theme_stylebox_override("panel",
		_paper_style(Color.from_string(str(def.get("color", "#888888")), Color.GRAY), 18))
	_plate.reset_size()
	_box.visible = true
	_plate.visible = true

	_text.text = str(s.get("text", ""))
	_text.visible_characters = 0
	_parsed = _text.get_parsed_text()
	_reveal = 0.0
	_pause = 0.0
	_letters = 0
	_cps = float(def.get("cps", 40.0)) * float(s.get("speed", 1.0))
	_typing = true


func _finish_line() -> void:
	_typing = false
	_text.visible_characters = -1


func _finish() -> void:
	if _done:
		return
	_done = true
	_typing = false
	finished.emit()


func _process(delta: float) -> void:
	_arrow.queue_redraw()

	if accept_input and Input.is_action_pressed("skip"):
		_skip_hold += delta
		_skip_label.text = "skipping" + ".".repeat(int(_skip_hold / SKIP_HOLD_SEC * 4.0))
		_skip_label.modulate.a = 1.0
		if _skip_hold >= SKIP_HOLD_SEC:
			_finish()
	elif _skip_hold > 0.0:
		_skip_hold = 0.0
		_skip_label.text = "hold Back / Esc to skip"
		_skip_label.modulate.a = 0.6

	if _wait > 0.0:
		_wait -= delta
		if _wait <= 0.0:
			_wait = 0.0
			_next()
		return
	if not _typing:
		return
	if _pause > 0.0:
		_pause -= delta
		return
	_reveal += delta * _cps
	while _typing and _text.visible_characters < int(_reveal):
		var idx := _text.visible_characters
		if idx >= _parsed.length():
			_finish_line()
			break
		_text.visible_characters = idx + 1
		_speak_char(idx)
		if _pause > 0.0:
			_reveal = _text.visible_characters
			break
	if _typing and _text.visible_characters >= _parsed.length():
		_finish_line()


func _speak_char(idx: int) -> void:
	var c := _parsed[idx]
	var v := Voice.vowel_for(_parsed, idx)
	if not v.is_empty():
		var vd: Dictionary = _char_def(_speaker).get("voice", {})
		if _letters % int(vd.get("blip_every", 2)) == 0:
			var ap: AudioStreamPlayer = _voice_players[_speaker]
			var variance := float(vd.get("variance", 0.08))
			var pitch := randf_range(1.0 - variance, 1.0 + variance)
			var q := _parsed.find("?", idx)
			if q != -1 and q - idx < 4:
				pitch *= 1.18  # questions lilt upward at the end
			ap.stream = _voices[_speaker].clips[v]
			ap.pitch_scale = pitch
			ap.play()
			_portraits[_speaker].talk()
			_portraits[_speaker].say_vowel(v)
		_letters += 1
	var at_break := idx + 1 >= _parsed.length() or _parsed[idx + 1] == " " or _parsed[idx + 1] == "\n"
	if at_break:
		if c in ".!?":
			_pause = 0.28
		elif c in ",;:":
			_pause = 0.12
		elif c == "-" or c == "…":
			_pause = 0.2


func _unhandled_input(event: InputEvent) -> void:
	if not accept_input or _done or event.is_echo() or not event.is_pressed():
		return
	if event.is_action_pressed("btn_south") or event.is_action_pressed("btn_east") \
			or event.is_action_pressed("start"):
		get_viewport().set_input_as_handled()
		advance()
