class_name DialoguePage
extends HSplitContainer
## Dialogue tab: pick a cutscene, build its steps (lines with speaker +
## emotion, entrances, exits, waits, backgrounds) and preview it in the real
## dialogue player.

var _scene := "intro"
var _sel := -1
var _scene_opt: OptionButton
var _list: ItemList
var _form: VBoxContainer
var _bg_box: HBoxContainer
var _bbcode_strip := RegEx.create_from_string("\\[[^\\]]*\\]")


func _ready() -> void:
	var left := VBoxContainer.new()
	left.custom_minimum_size.x = 580
	left.add_theme_constant_override("separation", 8)
	add_child(left)
	left.add_child(StudioUI.header("Cutscenes"))
	var top := StudioUI.hbox(left)
	_scene_opt = OptionButton.new()
	_scene_opt.focus_mode = Control.FOCUS_NONE
	_scene_opt.custom_minimum_size.x = 160
	_scene_opt.item_selected.connect(func(i: int) -> void:
		_scene = _scene_opt.get_item_text(i)
		_sel = -1
		refresh())
	top.add_child(_scene_opt)
	var new_name := LineEdit.new()
	new_name.placeholder_text = "new scene name, e.g. outro"
	new_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(new_name)
	top.add_child(StudioUI.button("Add scene", func() -> void: _add_scene(new_name.text)))
	top.add_child(StudioUI.button("Delete scene", _delete_scene))
	left.add_child(StudioUI.hint("\"intro\" plays before the stage; \"outro\" plays after the player clears it."))
	_bg_box = StudioUI.hbox(left)

	_list = ItemList.new()
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list.item_selected.connect(func(i: int) -> void:
		_sel = i
		_build_form())
	_list.item_activated.connect(func(i: int) -> void: Studio.instance.preview_cutscene(_cs(), i))
	left.add_child(_list)
	StudioUI.hbox(left, [
		StudioUI.button("+ Line", _add_line),
		StudioUI.button("+ Enter", func() -> void: _insert({"enter": _default_speaker()})),
		StudioUI.button("+ Exit", func() -> void: _insert({"exit": _default_speaker()})),
		StudioUI.button("+ Wait", func() -> void: _insert({"wait": 0.5})),
		StudioUI.button("+ Background", func() -> void: _insert({"bg": "#9fd3e0"})),
	])
	StudioUI.hbox(left, [
		StudioUI.button("Duplicate", _duplicate),
		StudioUI.button("Delete", _delete),
		StudioUI.button("▲ Up", func() -> void: _move(-1)),
		StudioUI.button("▼ Down", func() -> void: _move(1)),
	])
	StudioUI.hbox(left, [
		StudioUI.button("▶ Preview from start", func() -> void: Studio.instance.preview_cutscene(_cs(), 0)),
		StudioUI.button("▶ Preview from selected", func() -> void: Studio.instance.preview_cutscene(_cs(), maxi(_sel, 0))),
	])

	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var m := MarginContainer.new()
	m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + side, 14)
	scroll.add_child(m)
	_form = VBoxContainer.new()
	_form.add_theme_constant_override("separation", 10)
	m.add_child(_form)


func _scenes() -> Dictionary:
	return Studio.instance.project.cutscenes


func _cs() -> Dictionary:
	return _scenes()[_scene]


func _steps() -> Array:
	if not _cs().has("steps"):
		_cs()["steps"] = []
	return _cs().steps


func refresh() -> void:
	if _scenes().is_empty():
		_scenes()["intro"] = {"bg": "#9fd3e0", "steps": []}
	if not _scenes().has(_scene):
		_scene = str(_scenes().keys()[0])
	_scene_opt.clear()
	var i := 0
	for sid: String in _scenes():
		_scene_opt.add_item(sid)
		if sid == _scene:
			_scene_opt.select(i)
		i += 1
	_build_bg(_bg_box, _cs())
	_fill_list()
	_build_form()


func _add_scene(scene_name: String) -> void:
	scene_name = scene_name.strip_edges().to_lower().replace(" ", "_")
	if scene_name.is_empty() or _scenes().has(scene_name):
		Studio.instance.set_status("Scene name is empty or already used.", true)
		return
	Studio.instance.snapshot()
	_scenes()[scene_name] = {"bg": "#9fd3e0", "steps": []}
	_scene = scene_name
	_sel = -1
	refresh()


func _delete_scene() -> void:
	Studio.instance.snapshot()
	_scenes().erase(_scene)
	_sel = -1
	refresh()


## Background: a flat color, or an image (the image wins when set).
func _build_bg(box: HBoxContainer, holder: Dictionary) -> void:
	StudioUI.clear(box)
	var bg := str(holder.get("bg", "#9fd3e0"))
	var is_img := not bg.begins_with("#")
	box.add_child(StudioUI.label("Background"))
	var color_btn := StudioUI.color(Color.from_string(bg, Color("9fd3e0")) if not is_img else Color("9fd3e0"), func(_c: Color) -> void: pass)
	var fr := FileRow.new(bg if is_img else "", "image")
	color_btn.color_changed.connect(func(c: Color) -> void:
		if fr.path.is_empty():
			holder["bg"] = StudioUI.hex(c)
			Studio.instance.mark_dirty()
			_refresh_item())
	fr.changed.connect(func(path: String) -> void:
		holder["bg"] = path if not path.is_empty() else StudioUI.hex(color_btn.color)
		Studio.instance.mark_dirty()
		_refresh_item())
	box.add_child(color_btn)
	box.add_child(fr)


func _char_name(id: String) -> String:
	return str(Studio.instance.project.characters.get(id, {}).get("name", id + " (?)"))


func _summary(st: Dictionary) -> String:
	if st.has("say"):
		var emo := "  [%s]" % st.emotion if st.has("emotion") else ""
		var txt := _bbcode_strip.sub(str(st.get("text", "")), "", true).replace("\n", " ")
		return "%s%s:  %s" % [_char_name(str(st.say)), emo, txt if not txt.is_empty() else "(empty)"]
	if st.has("enter"):
		return "→  %s enters%s" % [_char_name(str(st.enter)), "  (%s)" % st.side if st.has("side") else ""]
	if st.has("exit"):
		return "←  %s exits" % _char_name(str(st.exit))
	if st.has("wait"):
		return "…  wait %.2fs" % float(st.wait)
	if st.has("bg"):
		return "▣  background → %s" % (str(st.bg) if str(st.bg).begins_with("#") else str(st.bg).get_file())
	return "?"


func _fill_list() -> void:
	_list.clear()
	for st: Dictionary in _steps():
		_list.add_item(_summary(st))
	if _sel >= _steps().size():
		_sel = _steps().size() - 1
	if _sel >= 0:
		_list.select(_sel)
		_list.ensure_current_is_visible()


func _refresh_item() -> void:
	if _sel >= 0 and _sel < _steps().size():
		_list.set_item_text(_sel, _summary(_steps()[_sel]))


func _default_speaker() -> String:
	var ids := Studio.instance.char_ids()
	# Alternate speakers: default to whoever didn't speak last.
	for i in range(mini(_sel, _steps().size() - 1), -1, -1):
		var st: Dictionary = _steps()[i]
		if st.has("say"):
			for id in ids:
				if id != st.say:
					return id
			return str(st.say)
	return str(Studio.instance.project.roles.get("player", ids[0] if not ids.is_empty() else ""))


func _add_line() -> void:
	_insert({"say": _default_speaker(), "text": ""})


func _insert(st: Dictionary) -> void:
	Studio.instance.snapshot()
	var idx := _sel + 1 if _sel >= 0 else _steps().size()
	_steps().insert(idx, st)
	_sel = idx
	_fill_list()
	_build_form()


func _duplicate() -> void:
	if _sel < 0:
		return
	_insert((_steps()[_sel] as Dictionary).duplicate(true))


func _delete() -> void:
	if _sel < 0:
		return
	Studio.instance.snapshot()
	_steps().remove_at(_sel)
	_sel = mini(_sel, _steps().size() - 1)
	_fill_list()
	_build_form()


func _move(dir: int) -> void:
	var to := _sel + dir
	if _sel < 0 or to < 0 or to >= _steps().size():
		return
	Studio.instance.snapshot()
	var st: Variant = _steps()[_sel]
	_steps().remove_at(_sel)
	_steps().insert(to, st)
	_sel = to
	_fill_list()


func _emotions_for(id: String) -> Array:
	var out: Array = Studio.EMOTIONS.duplicate()
	for e: String in Studio.instance.project.characters.get(id, {}).get("portraits", {}):
		if not e in out:
			out.append(e)
	return out


## Setter for optional keys: the "unset" value removes the key.
func _opt_field(st: Dictionary, key: String, unset: Variant, rebuild := false) -> Callable:
	return func(v: Variant) -> void:
		if v == unset:
			st.erase(key)
		else:
			st[key] = v
		Studio.instance.mark_dirty()
		_refresh_item()
		if rebuild:
			_build_form()


func _build_form() -> void:
	StudioUI.clear(_form)
	if _sel < 0 or _sel >= _steps().size():
		_form.add_child(StudioUI.header("Dialogue"))
		_form.add_child(StudioUI.hint("Select a step on the left, or add one with + Line. Double-click a step to preview from there.\n\nCharacters enter automatically the first time they speak; use + Enter / + Exit to bring them in or out silently."))
		return
	var st: Dictionary = _steps()[_sel]
	var ids := Studio.instance.char_ids()

	if st.has("say"):
		_form.add_child(StudioUI.header("Line %d" % (_sel + 1)))
		var g := StudioUI.grid(_form)
		StudioUI.row(g, "Speaker", StudioUI.option(ids, str(st.say), _opt_field(st, "say", null, true)))
		StudioUI.row(g, "Expression", StudioUI.option(["(no change)"] + _emotions_for(str(st.say)), str(st.get("emotion", "(no change)")),
			_opt_field(st, "emotion", "(no change)")))
		StudioUI.row(g, "Side", StudioUI.option(["auto", "left", "right"], str(st.get("side", "auto")), _opt_field(st, "side", "auto")))
		StudioUI.row(g, "Typing speed", StudioUI.spin(0.2, 3.0, 0.05, float(st.get("speed", 1.0)), _opt_field(st, "speed", 1.0), "×"))

		var te := TextEdit.new()
		te.text = str(st.get("text", ""))
		te.custom_minimum_size.y = 170
		te.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
		te.placeholder_text = "What do they say?"
		te.add_theme_font_size_override("font_size", 22)
		te.text_changed.connect(func() -> void:
			st["text"] = te.text
			Studio.instance.mark_dirty()
			_refresh_item())
		_form.add_child(te)
		StudioUI.hbox(_form, [
			StudioUI.label("Effects on selection:"),
			StudioUI.button("Wave", func() -> void: _wrap(te, "[wave amp=30 freq=6]", "[/wave]")),
			StudioUI.button("Shake", func() -> void: _wrap(te, "[shake rate=20 level=8]", "[/shake]")),
			StudioUI.button("Rainbow", func() -> void: _wrap(te, "[rainbow freq=0.3 sat=0.8 val=1]", "[/rainbow]")),
			StudioUI.button("Color", func() -> void: _wrap(te, "[color=#ff4f9a]", "[/color]")),
			StudioUI.button("Bold", func() -> void: _wrap(te, "[b]", "[/b]")),
		])
		_form.add_child(StudioUI.hint("Punctuation adds natural pauses: . ! ? pause longer, commas shorter. Questions lilt upward in pitch."))
		StudioUI.hbox(_form, [StudioUI.button("▶ Preview from this line", func() -> void:
			Studio.instance.preview_cutscene(_cs(), _sel))])
	elif st.has("enter"):
		_form.add_child(StudioUI.header("Enter"))
		var g := StudioUI.grid(_form)
		StudioUI.row(g, "Character", StudioUI.option(ids, str(st.enter), _opt_field(st, "enter", null, true)))
		StudioUI.row(g, "Side", StudioUI.option(["auto", "left", "right"], str(st.get("side", "auto")), _opt_field(st, "side", "auto")))
		StudioUI.row(g, "Expression", StudioUI.option(["(default)"] + _emotions_for(str(st.enter)), str(st.get("emotion", "(default)")),
			_opt_field(st, "emotion", "(default)")))
	elif st.has("exit"):
		_form.add_child(StudioUI.header("Exit"))
		var g := StudioUI.grid(_form)
		StudioUI.row(g, "Character", StudioUI.option(ids, str(st.exit), _opt_field(st, "exit", null)))
	elif st.has("wait"):
		_form.add_child(StudioUI.header("Wait"))
		var g := StudioUI.grid(_form)
		StudioUI.row(g, "Seconds", StudioUI.spin(0.05, 10, 0.05, float(st.wait), _opt_field(st, "wait", null), " s"))
	elif st.has("bg"):
		_form.add_child(StudioUI.header("Change background"))
		_build_bg(StudioUI.hbox(_form), st)


func _wrap(te: TextEdit, open: String, close: String) -> void:
	var sel := te.get_selected_text()
	if te.has_selection():
		te.delete_selection()
	te.insert_text_at_caret(open + sel + close)
	te.grab_focus()
