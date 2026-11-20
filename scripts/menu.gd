extends Control
## Level select (CONTINUE): unlocked story levels (cleared ones ticked), then
## any extra levels in res://levels, then Back. Esc / B goes back to the title.


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	Game.play_menu_music()
	var bg := ColorRect.new()
	bg.color = Color("2a2f6b")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 22)
	center.add_child(box)

	box.add_child(_title("LEVEL SELECT", 100))
	var first: Button = null
	var shown := {}
	for path: String in Game.unlocked_campaign():
		var l := Level.load_dir(path)
		if l == null:
			continue
		shown[path] = true
		var b := _button(("✓  " if l.get_id() in Game.cleared else "") + l.get_title(), l)
		box.add_child(b)
		if first == null:
			first = b
	var extras: Array[String] = []
	for path in Game.list_levels():
		if not shown.has(path) and not path in Game.CAMPAIGN:
			extras.append(path)
	if not extras.is_empty():
		box.add_child(_title("EXTRAS", 44))
		for path in extras:
			var l := Level.load_dir(path)
			if l:
				box.add_child(_button(l.get_title(), l))
	var back := Button.new()
	back.text = "BACK"
	back.custom_minimum_size = Vector2(640, 70)
	back.add_theme_font_size_override("font_size", 32)
	back.pressed.connect(Game.goto.bind(Game.MENU_SCENE))
	box.add_child(back)
	if first:
		first.grab_focus.call_deferred()
	else:
		back.grab_focus.call_deferred()


func _title(text: String, size: int) -> Label:
	var t := Label.new()
	t.text = text
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_font_size_override("font_size", size)
	t.add_theme_color_override("font_color", Color("ffd34f"))
	t.add_theme_color_override("font_outline_color", Color("2b1d14"))
	t.add_theme_constant_override("outline_size", maxi(8, size / 5))
	return t


func _button(text: String, l: Level) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(640, 90)
	b.add_theme_font_size_override("font_size", 44)
	b.pressed.connect(Game.play_level.bind(l))
	return b


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		Game.goto(Game.MENU_SCENE)
