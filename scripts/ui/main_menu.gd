extends Node3D
## Title screen: the logo up top, Hop dancing on a paper stage to the menu
## music, and four options around him. Hop points at whichever is highlighted,
## re-hitting the point on every beat.
##
## Controls: arrows / D-pad / mouse to move, Enter / A to pick.

const OPTIONS := ["START", "FREEPLAY", "OPTIONS", "EXIT"]
## Where each option sits (screen, 1920x1080) and which way Hop points.
const SLOTS := [
	{"pos": Vector2(330, 470), "side": "left", "high": true},     # START
	{"pos": Vector2(330, 760), "side": "left", "high": false},    # FREEPLAY
	{"pos": Vector2(1590, 470), "side": "right", "high": true},   # OPTIONS
	{"pos": Vector2(1590, 760), "side": "right", "high": false},  # EXIT
]
const INK := Color("2b1d14")
const PAPER := Color("fffaf0")
const HILITE := Color("ffd34f")

## Pointing poses (offsets from rest, like Actions). Front-facing rig:
## arm_r is on screen right (+roll raises it), arm_l on screen left (-roll raises).
const POINT := {
	"left_high": {"arm_l": {"rot": [-14, 0, -82], "bend": -6, "scale": [0.9, 1.18]},
		"arm_r": {"rot": [0, 0, 30], "bend": -25}, "torso": {"rot": [0, 3, 10], "bend": 10},
		"head": {"rot": [-10, 4, 12]}, "puppet": {"rot": [0, 0, 4]}},
	"left_low": {"arm_l": {"rot": [-14, 0, -30], "bend": -6, "scale": [0.9, 1.18]},
		"arm_r": {"rot": [0, 0, 30], "bend": -25}, "torso": {"rot": [6, 3, 12], "bend": 12},
		"head": {"rot": [6, 4, 8]}, "puppet": {"rot": [0, 0, 5]}},
	"right_high": {"arm_r": {"rot": [-14, 0, 82], "bend": 6, "scale": [0.9, 1.18]},
		"arm_l": {"rot": [0, 0, -30], "bend": 25}, "torso": {"rot": [0, -3, -10], "bend": -10},
		"head": {"rot": [-10, -4, -12]}, "puppet": {"rot": [0, 0, -4]}},
	"right_low": {"arm_r": {"rot": [-14, 0, 30], "bend": 6, "scale": [0.9, 1.18]},
		"arm_l": {"rot": [0, 0, -30], "bend": 25}, "torso": {"rot": [6, -3, -12], "bend": -12},
		"head": {"rot": [6, -4, -8]}, "puppet": {"rot": [0, 0, -5]}},
}

var sel := 0
var hop: PaperRig
var _cam: Camera3D
var _logo: Node3D
const LOGO_HEIGHT := 1.75  # metres; ~400 px tall on screen
const LOGO_POS := Vector3(0, 2.76, 0.0)  # between the stars and Hop (z 0.3)
var _cards: Array[PanelContainer] = []
var _labels: Array[Label] = []
var _help: Label
var _last_beat := -1
var _busy := false
var _blip_move: AudioStream
var _blip_ok: AudioStream
var _sfx: AudioStreamPlayer
var _confetti: Array[PaperPart] = []
var _glow: MeshInstance3D


func _ready() -> void:
	Game.play_menu_music()
	_build_world()
	_build_ui()
	_blip_move = Synth.blip(660.0, 0.05, 0.35)
	_blip_ok = Synth.blip(990.0, 0.12, 0.45, 0.3)
	_sfx = AudioStreamPlayer.new()
	_sfx.bus = "Effects"
	add_child(_sfx)
	sel = 0
	_select(sel, true)


# --- World -------------------------------------------------------------------------

func _build_world() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("2a2f6b")
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	_cam = Camera3D.new()
	_cam.position = Vector3(0, 1.75, 7.6)
	_cam.fov = 34.0
	add_child(_cam)
	_cam.look_at(Vector3(0, 1.45, 0))

	# Backdrop: a big paper sunburst behind Hop, curtains, a round paper stage.
	var burst := _flat(_sunburst(900, Color("3b438f"), Color("323a80")), Vector3(0, -1.5, -3.0), 0.016, Vector2(0.5, 0.5))
	burst.name = "Burst"
	_glow = _make_glow(Vector3(0, 1.6, -1.2), 2.6, Color(1.0, 0.85, 0.45, 0.35))
	for side in [-1, 1]:
		var cur := PlaceholderArt.card(260, 900, Color("c8435a"), 0.15, 6.0, 6.0)
		for i in 5:
			cur.fill_rect(Rect2i(30 + i * 44, 20, 10, 860), Color("a83248"))
		var c := _flat(cur, Vector3(side * 5.4, -0.5, -1.0), 0.011, Vector2(0.5, 1.0))
		c.wrap = 25.0
	var stage_img := PlaceholderArt.card(900, 260, Color("e0b040"), 0.5, 7.0, 7.0)
	PlaceholderArt.dot(stage_img, Vector2(450, 130), 90, Color("eac35a"))
	var st := _flat(stage_img, Vector3(0, 0.0, 0.2), 0.0052, Vector2(0.5, 0.5))
	st.rotation_degrees.x = -90.0
	# Confetti stars that bop on the beat.
	for i in 14:
		var col: Color = [Color("ff4f9a"), Color("4fb06a"), Color("3fc1c9"), HILITE][i % 4]
		var star := _flat(_star_img(60, col), Vector3(randf_range(-4.5, 4.5), randf_range(0.6, 4.2), randf_range(-2.6, -1.4)),
			0.006, Vector2(0.5, 0.5))
		star.rotation_degrees.z = randf_range(-30, 30)
		_confetti.append(star)

	_logo = _make_logo()

	hop = RigBuilder.build("hop", "Hop") if RigBuilder.exists("hop") else PlaceholderArt.build_rig("Hop", Color("4fa3e8"), Color("f2c08a"))
	hop.position = Vector3(0, 0, 0.3)
	hop.pose_hold = 0.48
	add_child(hop)


## The drawn logo as a paper cutout in the scene, so Hop dances in front of it.
## Falls back to a text card if the art is missing.
func _make_logo() -> Node3D:
	var holder := Node3D.new()
	holder.position = LOGO_POS
	add_child(holder)
	var img: Image
	if ResourceLoader.exists(PaperUI.LOGO):
		var full := (load(PaperUI.LOGO) as Texture2D).get_image()
		img = full.get_region(full.get_used_rect())
	else:
		img = PlaceholderArt.card(1200, 300, HILITE, 0.2, 6.0, 6.0)
	var px := LOGO_HEIGHT / img.get_height()
	# A soft shadow card just behind it, then the logo.
	var shadow := img.duplicate() as Image
	for y in shadow.get_height():
		for x in shadow.get_width():
			var a := shadow.get_pixel(x, y).a
			shadow.set_pixel(x, y, Color(0.1, 0.07, 0.05, a * 0.55))
	var parts: Array[PaperPart] = []
	for im: Image in [shadow, img]:
		var p := PaperPart.new()
		p.texture = PlaceholderArt.tex(im)
		p.pixel_size = px
		p.pivot_px = Vector2(im.get_width(), im.get_height()) * 0.5
		holder.add_child(p)
		parts.append(p)
	parts[0].position = Vector3(0.06, -0.07, -0.02)
	return holder


func _flat(img: Image, pos: Vector3, px: float, pivot: Vector2) -> PaperPart:
	var p := PaperPart.new()
	p.texture = PlaceholderArt.tex(img)
	p.pixel_size = px
	p.pivot_px = pivot * Vector2(img.get_width(), img.get_height())
	p.position = pos
	add_child(p)
	return p


func _sunburst(size: int, a: Color, b: Color) -> Image:
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var c := Vector2(size, size) * 0.5
	for y in size:
		for x in size:
			var d := Vector2(x, y) - c
			if d.length() > size * 0.5:
				img.set_pixel(x, y, Color(0, 0, 0, 0))
				continue
			var ang := fposmod(atan2(d.y, d.x), TAU)
			img.set_pixel(x, y, a if int(ang / (TAU / 24.0)) % 2 == 0 else b)
	return img


func _star_img(s: int, col: Color) -> Image:
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var pts := PackedVector2Array()
	for i in 10:
		var a := i * PI / 5.0 - PI / 2.0
		pts.append(Vector2(s, s) * 0.5 + Vector2(cos(a), sin(a)) * (s * 0.48 if i % 2 == 0 else s * 0.2))
	for y in s:
		for x in s:
			if Geometry2D.is_point_in_polygon(Vector2(x + 0.5, y + 0.5), pts):
				img.set_pixel(x, y, col)
	return img


func _make_glow(pos: Vector3, radius: float, col: Color) -> MeshInstance3D:
	var g := GradientTexture2D.new()
	g.fill = GradientTexture2D.FILL_RADIAL
	g.fill_from = Vector2(0.5, 0.5)
	g.fill_to = Vector2(1.0, 0.5)
	var grad := Gradient.new()
	grad.set_color(0, Color.WHITE)
	grad.set_color(1, Color(1, 1, 1, 0))
	g.gradient = grad
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_texture = g
	m.albedo_color = col
	var q := QuadMesh.new()
	q.size = Vector2.ONE * radius * 2.0
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.material_override = m
	mi.position = pos
	add_child(mi)
	return mi


# --- UI ----------------------------------------------------------------------------

func _build_ui() -> void:
	var ui := CanvasLayer.new()
	add_child(ui)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(root)


	if Game.DEMO:
		_add_demo_labels(root)

	for i in OPTIONS.size():
		var card := PanelContainer.new()
		var sb := StyleBoxFlat.new()
		sb.bg_color = PAPER
		sb.border_color = INK
		sb.set_border_width_all(7)
		sb.set_corner_radius_all(24)
		sb.shadow_color = Color(INK, 0.45)
		sb.shadow_offset = Vector2(8, 10)
		sb.content_margin_left = 44
		sb.content_margin_right = 44
		sb.content_margin_top = 8
		sb.content_margin_bottom = 12
		card.add_theme_stylebox_override("panel", sb)
		var l := Label.new()
		l.text = OPTIONS[i]
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.add_theme_font_size_override("font_size", 64)
		l.add_theme_color_override("font_color", INK)
		card.add_child(l)
		root.add_child(card)
		card.mouse_filter = Control.MOUSE_FILTER_STOP
		card.mouse_entered.connect(func() -> void: _select(i))
		card.gui_input.connect(func(e: InputEvent) -> void:
			if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
				_select(i, true)
				_confirm())
		_cards.append(card)
		_labels.append(l)
	_layout_cards()

	_help = Label.new()
	_help.text = "◀ ▲ ▼ ▶  choose      A / Enter  select"
	_help.add_theme_font_size_override("font_size", 28)
	_help.add_theme_color_override("font_color", Color(PAPER, 0.85))
	_help.add_theme_color_override("font_outline_color", INK)
	_help.add_theme_constant_override("outline_size", 8)
	_help.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_help.size = Vector2(1920, 40)
	_help.position = Vector2(0, 1020)
	root.add_child(_help)


func _layout_cards() -> void:
	for i in _cards.size():
		var c := _cards[i]
		c.reset_size()
		c.size = c.get_combined_minimum_size()
		c.pivot_offset = c.size * 0.5
		c.position = (SLOTS[i].pos as Vector2) - c.size * 0.5


func _select(i: int, quiet := false) -> void:
	if _busy:
		return
	var changed := i != sel
	sel = i
	for k in _cards.size():
		var sb := _cards[k].get_theme_stylebox("panel") as StyleBoxFlat
		var on := k == sel
		sb.bg_color = HILITE if on else PAPER
	var s: Dictionary = SLOTS[sel]
	hop.pose_dict(POINT["%s_%s" % [s.side, "high" if s.high else "low"]])
	if changed and not quiet:
		_sfx.stream = _blip_move
		_sfx.play()


func _move(dir: Vector2i) -> void:
	# 2x2 grid: column = left/right, row = top/bottom
	var col := 0 if sel < 2 else 1
	var row := sel % 2
	if dir.x != 0:
		col = clampi(col + dir.x, 0, 1)
	if dir.y != 0:
		row = clampi(row + dir.y, 0, 1)
	_select(col * 2 + row)


func _unhandled_input(event: InputEvent) -> void:
	if _busy or event.is_echo() or not event.is_pressed():
		return
	if event.is_action_pressed("ui_up"):
		_move(Vector2i(0, -1))
	elif event.is_action_pressed("ui_down"):
		_move(Vector2i(0, 1))
	elif event.is_action_pressed("ui_left"):
		_move(Vector2i(-1, 0))
	elif event.is_action_pressed("ui_right"):
		_move(Vector2i(1, 0))
	elif event.is_action_pressed("ui_accept"):
		_confirm()


func _confirm() -> void:
	if _busy:
		return
	var opt: String = OPTIONS[sel]
	_busy = true
	_sfx.stream = _blip_ok
	_sfx.play()
	hop.spin(0.45)
	hop.act("cheer")
	var card := _cards[sel]
	var t := create_tween()
	t.tween_property(card, "scale", Vector2.ONE * 1.35, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(card, "scale", Vector2.ONE * 1.15, 0.2)
	t.tween_interval(0.25)
	t.tween_callback(_go.bind(opt))


func _go(opt: String) -> void:
	match opt:
		"START":
			Game.goto(Game.SAVE_SELECT_SCENE)
		"FREEPLAY":
			Game.goto(Game.FREEPLAY_SCENE)
		"OPTIONS":
			Game.goto(Game.OPTIONS_SCENE)
		"EXIT":
			get_tree().quit()


# --- Beat ---------------------------------------------------------------------------

func _process(delta: float) -> void:
	var b := Game.menu_beat()
	hop.set_beat(b)
	hop.energy = 1.0
	var whole := floori(b)
	if whole != _last_beat:
		_last_beat = whole
		if not _busy:
			var s: Dictionary = SLOTS[sel]
			hop.pose_dict(POINT["%s_%s" % [s.side, "high" if s.high else "low"]])
	var hit := pow(1.0 - fposmod(b, 1.0), 3.0)
	_logo.scale = Vector3.ONE * (1.0 + 0.045 * hit)
	_logo.rotation_degrees.z = sin(b * PI * 0.5) * 2.0
	for k in _cards.size():
		var c := _cards[k]
		if k == sel:
			if not _busy:
				c.scale = Vector2.ONE * (1.15 + 0.05 * hit)
			c.rotation_degrees = sin(b * PI) * 3.0
		else:
			c.scale = Vector2.ONE * (1.0 + 0.02 * hit)
			c.rotation_degrees = sin(b * PI * 0.5 + k) * 1.5
	for i in _confetti.size():
		var st := _confetti[i]
		st.rotation_degrees.z += delta * (20.0 + i * 3.0) * (1 if i % 2 == 0 else -1)
		st.scale = Vector3.ONE * (1.0 + 0.25 * pow(1.0 - fposmod(b + i * 0.25, 1.0), 3.0))
	var burst := get_node_or_null("Burst") as Node3D
	if burst:
		burst.rotation_degrees.z = b * 3.0
	(_glow.material_override as StandardMaterial3D).albedo_color.a = 0.25 + 0.15 * hit
	_cam.position.x = sin(b * PI * 0.125) * 0.25
	_cam.look_at(Vector3(0, 1.45, 0))


## Demo build: a tilted EARLY ACCESS DEMO sticker on the logo's corner.
func _add_demo_labels(root: Control) -> void:
	var sticker := PaperUI.card(Color("ff6b8a"), 6, 14, Vector4(22, 4, 22, 8))
	var l := PaperUI.label("EARLY ACCESS DEMO", 34, PAPER, HORIZONTAL_ALIGNMENT_CENTER)
	l.add_theme_color_override("font_outline_color", INK)
	l.add_theme_constant_override("outline_size", 8)
	sticker.add_child(l)
	root.add_child(sticker)
	sticker.reset_size()
	sticker.size = sticker.get_combined_minimum_size()
	sticker.pivot_offset = sticker.size * 0.5
	sticker.position = Vector2(1215, 120)
	sticker.rotation_degrees = -8.0
