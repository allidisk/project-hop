class_name CharactersPage
extends HSplitContainer
## Characters tab: names, colors, babble voices (5 recorded vowels) and
## emotion portraits, with a "test voice" preview in the real dialogue box.

var _sel := ""
var _list: ItemList
var _form: VBoxContainer
var _test_text := "Hey there! How's it going? Let's hop to it!"


func _ready() -> void:
	var left := VBoxContainer.new()
	left.custom_minimum_size.x = 300
	add_child(left)
	left.add_child(StudioUI.header("Characters"))
	_list = ItemList.new()
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list.item_selected.connect(func(i: int) -> void:
		_sel = str(_list.get_item_metadata(i))
		_build_form())
	left.add_child(_list)
	StudioUI.hbox(left, [
		StudioUI.button("Add", _add),
		StudioUI.button("Duplicate", _duplicate),
		StudioUI.button("Delete", _delete),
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


func _chars() -> Dictionary:
	return Studio.instance.project.characters


func _c() -> Dictionary:
	return _chars().get(_sel, {})


func refresh() -> void:
	if not _chars().has(_sel):
		_sel = "" if _chars().is_empty() else str(_chars().keys()[0])
	_fill_list()
	_build_form()


func _fill_list() -> void:
	_list.clear()
	for id: String in _chars():
		var c: Dictionary = _chars()[id]
		var i := _list.add_item("%s   (%s)" % [c.get("name", id), id])
		_list.set_item_metadata(i, id)
		_list.set_item_custom_fg_color(i, Color.from_string(str(c.get("color", "#ffffff")), Color.WHITE).lightened(0.3))
		if id == _sel:
			_list.select(i)


func _add() -> void:
	Studio.instance.snapshot()
	var n := 1
	while _chars().has("character_%d" % n):
		n += 1
	_sel = "character_%d" % n
	_chars()[_sel] = Studio.default_character("New Character", "#9a7bd1", "left", 220.0)
	refresh()


func _duplicate() -> void:
	if _sel.is_empty():
		return
	Studio.instance.snapshot()
	var id := _sel + "_copy"
	while _chars().has(id):
		id += "_copy"
	_chars()[id] = _c().duplicate(true)
	_sel = id
	refresh()


func _delete() -> void:
	if _sel.is_empty():
		return
	for role: String in Studio.instance.project.roles:
		if Studio.instance.project.roles[role] == _sel:
			Studio.instance.set_status("'%s' is the %s — pick someone else on the Song tab first." % [_sel, role], true)
			return
	Studio.instance.snapshot()
	_chars().erase(_sel)
	_sel = ""
	refresh()


func _rename(new_id: String) -> void:
	new_id = new_id.strip_edges().to_lower().replace(" ", "_")
	if new_id == _sel:
		return
	if new_id.is_empty() or _chars().has(new_id):
		Studio.instance.set_status("Id '%s' is empty or already taken." % new_id, true)
		_build_form()
		return
	var p := Studio.instance.project
	Studio.instance.snapshot()
	_chars()[new_id] = _chars()[_sel]
	_chars().erase(_sel)
	for role: String in p.roles:
		if p.roles[role] == _sel:
			p.roles[role] = new_id
	for sid: String in p.cutscenes:
		for st: Dictionary in p.cutscenes[sid].get("steps", []):
			for key in ["say", "enter", "exit"]:
				if st.get(key) == _sel:
					st[key] = new_id
	_sel = new_id
	refresh()


func _field(key: String, after := Callable()) -> Callable:
	return func(v: Variant) -> void:
		_c()[key] = v
		Studio.instance.mark_dirty()
		if after.is_valid():
			after.call()


func _voice_field(key: String, as_int := false) -> Callable:
	return func(v: Variant) -> void:
		_c().voice[key] = int(v) if as_int else v
		Studio.instance.mark_dirty()


func _build_form() -> void:
	StudioUI.clear(_form)
	if _sel.is_empty():
		_form.add_child(StudioUI.hint("Add a character on the left."))
		return
	var c := _c()

	_form.add_child(StudioUI.header("Character"))
	var g := StudioUI.grid(_form)
	var id_edit := LineEdit.new()
	id_edit.text = _sel
	id_edit.tooltip_text = "Internal id used by the chart and dialogue. Press Enter to rename."
	id_edit.text_submitted.connect(_rename)
	id_edit.focus_exited.connect(func() -> void: _rename(id_edit.text))
	StudioUI.row(g, "Id", id_edit)
	StudioUI.row(g, "Display name", StudioUI.line(str(c.name), _field("name", _fill_list)))
	StudioUI.row(g, "Name plate color", StudioUI.color(Color.from_string(str(c.color), Color.GRAY),
		func(col: Color) -> void:
			_c().color = StudioUI.hex(col)
			Studio.instance.mark_dirty()
			_fill_list()))
	StudioUI.row(g, "Default side", StudioUI.option(["left", "right"], str(c.side), _field("side")))
	StudioUI.row(g, "Typing speed", StudioUI.spin(5, 150, 1, float(c.cps), _field("cps"), " letters/s"))
	var rigs: Array = ["(placeholder)"]
	rigs.append_array(RigBuilder.available())
	StudioUI.row(g, "Stage rig", StudioUI.option(rigs, str(c.get("rig", "")) if c.has("rig") else "(placeholder)",
		func(v: String) -> void:
			if v == "(placeholder)":
				_c().erase("rig")
			else:
				_c()["rig"] = v
			Studio.instance.mark_dirty()))

	_form.add_child(HSeparator.new())
	_form.add_child(StudioUI.header("Voice"))
	_form.add_child(StudioUI.hint("Five short vowel sounds (use \"oo\" for u). Dialogue plays one per letter or two, so keep each under ~0.15 s with no silence at the start. Missing vowels are synthesized."))
	var vc: Dictionary = c.voice.clips
	var gv := StudioUI.grid(_form)
	for v in Studio.VOWELS:
		var fr := FileRow.new(str(vc.get(v, "")), "audio")
		fr.changed.connect(func(path: String) -> void:
			if path.is_empty():
				_c().voice.clips.erase(v)
			else:
				_c().voice.clips[v] = path
			Studio.instance.mark_dirty())
		StudioUI.row(gv, "Vowel  %s" % ("U (oo)" if v == "u" else v.to_upper()), fr)
	var pick_dir := func() -> void:
		Studio.instance.pick_file(PackedStringArray(), _fill_vowels, FileDialog.FILE_MODE_OPEN_DIR)
	StudioUI.hbox(_form, [StudioUI.button("Fill vowels from folder…", pick_dir,
		"Picks up a/e/i/o/u (or ah/eh/ee/oh/oo) files in a folder")])
	var gv2 := StudioUI.grid(_form)
	StudioUI.row(gv2, "Pitch wobble", StudioUI.spin(0, 0.5, 0.01, float(c.voice.get("variance", 0.08)), _voice_field("variance")))
	StudioUI.row(gv2, "Letters per sound", StudioUI.spin(1, 6, 1, float(c.voice.get("blip_every", 2)), _voice_field("blip_every", true)))
	StudioUI.row(gv2, "Max overlapping", StudioUI.spin(1, 6, 1, float(c.voice.get("overlap", 2)), _voice_field("overlap", true)))
	StudioUI.row(gv2, "Volume", StudioUI.spin(-30, 12, 0.5, float(c.voice.get("volume_db", -4.0)), _voice_field("volume_db"), " dB"))
	StudioUI.row(gv2, "Synth pitch", StudioUI.spin(60, 900, 1, float(c.voice.get("pitch", 220)), _voice_field("pitch"), " Hz"))
	var test := StudioUI.line(_test_text, func(t: String) -> void: _test_text = t)
	test.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	StudioUI.hbox(_form, [test, StudioUI.button("▶ Test voice", func() -> void:
		Studio.instance.preview_cutscene({"bg": "#9fd3e0", "steps": [{"say": _sel, "text": _test_text}]}))])

	_form.add_child(HSeparator.new())
	_form.add_child(StudioUI.header("Portraits"))
	_form.add_child(StudioUI.hint("Bust portraits facing right, transparent PNG (about 640×780). The speaker on the right is mirrored automatically. Emotions without art show a placeholder."))
	var emotions: Array[String] = Studio.EMOTIONS.duplicate()
	for e: String in c.portraits:
		if not e in emotions:
			emotions.append(e)
	for e in emotions:
		var thumb := TextureRect.new()
		thumb.custom_minimum_size = Vector2(72, 72)
		thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		thumb.texture = AssetLoader.texture(str(c.portraits.get(e, "")))
		var fr := FileRow.new(str(c.portraits.get(e, "")), "image")
		fr.changed.connect(func(path: String) -> void:
			_c().portraits[e] = path
			thumb.texture = AssetLoader.texture(path)
			Studio.instance.mark_dirty())
		var l := StudioUI.label(e)
		l.custom_minimum_size.x = 120
		var row := StudioUI.hbox(_form, [l, thumb, fr])
		if not e in Studio.EMOTIONS:
			row.add_child(StudioUI.button("Remove emotion", func() -> void:
				Studio.instance.snapshot()
				_c().portraits.erase(e)
				_build_form()))
	var new_e := LineEdit.new()
	new_e.placeholder_text = "new emotion, e.g. angry"
	new_e.custom_minimum_size.x = 260
	StudioUI.hbox(_form, [new_e, StudioUI.button("Add emotion", func() -> void:
		var e := new_e.text.strip_edges().to_lower()
		if not e.is_empty() and not _c().portraits.has(e):
			Studio.instance.snapshot()
			_c().portraits[e] = ""
			_build_form())])

	_form.add_child(HSeparator.new())
	_form.add_child(StudioUI.header("Placeholder colors"))
	_form.add_child(StudioUI.hint("Used for stand-in art until real portraits and rigs exist."))
	var gp := StudioUI.grid(_form)
	for pair: Array in [["outfit", "Outfit"], ["skin", "Skin"]]:
		StudioUI.row(gp, pair[1], StudioUI.color(Color.from_string(str(c.placeholder.get(pair[0], "#888888")), Color.GRAY),
			func(col: Color) -> void:
				_c().placeholder[pair[0]] = StudioUI.hex(col)
				Studio.instance.mark_dirty()))


func _fill_vowels(dir: String) -> void:
	var n := 0
	for v: String in Voice.CLIP_NAMES:
		var p := Voice._find_clip(dir, Voice.CLIP_NAMES[v])
		if not p.is_empty():
			_c().voice.clips[v] = p
			n += 1
	Studio.instance.mark_dirty()
	Studio.instance.set_status("Found %d/5 vowels in %s" % [n, dir.get_file()])
	_build_form()
