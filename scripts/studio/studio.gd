class_name Studio
extends Control
## Hop Studio: the level authoring tool.
## Tabs: Song (info, stems, vocal clips, freestyle) · Characters (voices,
## portraits) · Dialogue (cutscenes with live preview) · Chart (timeline).
## Saves .hopstudio projects (JSON, absolute file paths) and exports .zip
## level packages that the game loads directly.

static var instance: Studio

const BUTTONS: Array[String] = ["north", "east", "south", "west", "l", "r"]
const BUTTON_NAMES := {
	"north": "North (Y / △ / W)", "east": "East (B / ○ / D)", "south": "South (A / ✕ / S)",
	"west": "West (X / □ / A)", "l": "L shoulder (Q)", "r": "R shoulder (E)",
}
const EMOTIONS: Array[String] = ["neutral", "happy", "surprised", "sad", "sleepy"]
const VOWELS: Array[String] = ["a", "e", "i", "o", "u"]
static var PROJECT_FILTER := PackedStringArray(["*.hopstudio ; Hop Studio project"])
static var ZIP_FILTER := PackedStringArray(["*.zip ; Level package"])
static var AUDIO_FILTER := PackedStringArray(["*.wav, *.ogg, *.mp3 ; Audio"])
static var IMAGE_FILTER := PackedStringArray(["*.png, *.jpg, *.jpeg, *.webp ; Images"])

var project: Dictionary = {}
var project_path := ""
var dirty := false

var _undo: Array[String] = []
var _tabs: TabContainer
var _pages: Array[Control] = []
var _status: Label
var _audio_preview: AudioStreamPlayer
var _audio_preview_path := ""
var _preview_overlay: Control
var _preview_cutscene: Control
var _peaks_cache := {}


func _ready() -> void:
	instance = self
	var win := get_window()
	win.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	win.min_size = Vector2i(1280, 760)
	win.size = Vector2i(1600, 940)
	win.move_to_center()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var th := Theme.new()
	th.default_font_size = 17
	theme = th

	var bg := ColorRect.new()
	bg.color = Color("23201d")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 10)
	add_child(margin)
	var root := VBoxContainer.new()
	margin.add_child(root)

	var bar := StudioUI.hbox(root, [
		StudioUI.button("New", func() -> void: _confirm_discard(new_project)),
		StudioUI.button("Open…", func() -> void: _confirm_discard(func() -> void: pick_file(PROJECT_FILTER, open_project))),
		StudioUI.button("Save", save, "Ctrl+S"),
		StudioUI.button("Save As…", save_as),
		VSeparator.new(),
		StudioUI.button("Check Level", show_validation, "List problems before exporting"),
		StudioUI.button("Export .zip…", export_dialog, "Package everything to send"),
		StudioUI.button("Import .zip…", func() -> void: _confirm_discard(func() -> void: pick_file(ZIP_FILTER, import_zip)),
			"Open an exported level package for editing"),
		VSeparator.new(),
		StudioUI.button("Undo", undo, "Ctrl+Z"),
	])
	_status = Label.new()
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_status.clip_text = true
	bar.add_child(_status)

	_tabs = TabContainer.new()
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(_tabs)
	var names := ["Song", "Characters", "Dialogue", "Chart"]
	_pages = [SongPage.new(), CharactersPage.new(), DialoguePage.new(), ChartPage.new()]
	for i in _pages.size():
		_pages[i].name = names[i]
		_tabs.add_child(_pages[i])
	_tabs.tab_changed.connect(func(_t: int) -> void: refresh_current())

	_audio_preview = AudioStreamPlayer.new()
	add_child(_audio_preview)
	new_project()


# --- Project ----------------------------------------------------------------

static func default_character(display: String, color: String, side: String, pitch: float) -> Dictionary:
	return {
		"name": display, "color": color, "side": side, "cps": 40,
		"voice": {"pitch": pitch, "variance": 0.08, "blip_every": 2, "overlap": 2, "length": 0.075, "clips": {}},
		"portraits": {},
		"placeholder": {"outfit": color, "skin": "#ffd29c"},
	}


static func default_project() -> Dictionary:
	var fs := {}
	for b in BUTTONS:
		fs[b] = []
	return {
		"format": 1, "id": "new_level", "title": "New Level",
		"bpm": 100.0, "offset": 0.0, "lead_in": 4, "beats_per_bar": 4,
		"audio": {"instrumental": "", "instrumental_bad": "", "instrumental_terrible": "", "teacher": "", "player_full": ""},
		"clips": {}, "freestyle": fs,
		"characters": {
			"teacher": default_character("Teacher", "#e86f4f", "left", 280.0),
			"player": default_character("Player", "#4fa3e8", "right", 190.0),
		},
		"roles": {"teacher": "teacher", "player": "player"},
		"cutscenes": {"intro": {"bg": "#9fd3e0", "steps": []}},
		"chart": {"phrases": [], "sections": [], "subtitles": []},
	}


## Fill in missing keys and convert older/compact formats to what the editor expects.
static func normalize(d: Dictionary) -> Dictionary:
	var base := default_project()
	for k: String in base:
		if not d.has(k):
			d[k] = base[k]
	for k: String in base["audio"]:
		if not d["audio"].has(k):
			d["audio"][k] = ""
	for b in BUTTONS:
		if not d["freestyle"].has(b):
			d["freestyle"][b] = []
	for cid: String in d["characters"]:
		var c: Dictionary = d["characters"][cid]
		var def := default_character(cid, "#888888", "left", 220.0)
		for k: String in def:
			if not c.has(k):
				c[k] = def[k]
		var vc: Variant = c["voice"].get("clips", {})
		if not c["voice"].has("clips"):
			c["voice"]["clips"] = {}
		if vc is String:  # folder -> explicit vowel files
			var dir: String = vc
			var m := {}
			for v: String in Voice.CLIP_NAMES:
				var p := Voice._find_clip(dir, Voice.CLIP_NAMES[v])
				if not p.is_empty():
					m[v] = p
			c["voice"]["clips"] = m
		elif not vc is Dictionary:
			c["voice"]["clips"] = {}
	var cursor := 0.0
	for p: Dictionary in d["chart"].get("phrases", []):
		if not p.has("start"):
			p["start"] = cursor
		p["length"] = float(p.get("length", 4))
		cursor = float(p["start"]) + ChartTimeline.span(p)
		var had_response := p.has("response")
		for lane in ["notes", "response"]:
			var src: Array = p.get(lane, []) if lane == "notes" or had_response else p.get("notes", [])
			var out: Array = []
			for nd: Variant in src:
				var n := Chart.parse_note(0.0, nd, lane == "response" and had_response)
				var nn := {"b": n.beat, "btn": n.button, "text": n.text}
				if not n.act.is_empty():
					nn["act"] = n.act
				if lane == "response":
					nn["clip"] = n.clip
					if n.end_beat > 0.0:
						nn["len"] = n.end_beat  # parse_note keeps "len" here
				out.append(nn)
			p[lane] = out
		if ChartTimeline.is_solo(p):
			p["response"] = []
	for key in ["sections", "subtitles"]:
		if not d["chart"].get(key) is Array:
			d["chart"][key] = []
	for sub: Dictionary in d["chart"]["subtitles"]:
		sub["len"] = float(sub.get("len", 4.0))
		sub["text"] = str(sub.get("text", ""))
		sub["who"] = str(sub.get("who", ""))
	return d


func new_project() -> void:
	project = default_project()
	project_path = ""
	_reset_session()
	set_status("New project.")


func open_project(path: String) -> void:
	var f := FileAccess.open(path, FileAccess.READ)
	var d: Variant = JSON.parse_string(f.get_as_text()) if f else null
	if not d is Dictionary:
		set_status("Could not read %s" % path.get_file(), true)
		return
	project = normalize(d)
	project_path = path
	_reset_session()
	set_status("Opened %s" % path.get_file())


func import_zip(path: String) -> void:
	var man := LevelPackage.read_manifest(path)
	if man.is_empty():
		set_status("Not a level package: %s" % path.get_file(), true)
		return
	var dest := ProjectSettings.globalize_path("user://studio_imports/%s" % str(man.get("id", "level")).validate_filename())
	var err := LevelPackage.extract_zip(path, dest)
	if not err.is_empty():
		set_status(err, true)
		return
	project = normalize(Level.resolve_paths(man, dest))
	project_path = ""
	_reset_session()
	set_status("Imported %s (Save As to keep it as a project)" % path.get_file())


func save() -> void:
	if project_path.is_empty():
		save_as()
	else:
		_write(project_path)


func save_as() -> void:
	var done := func(p: String) -> void:
		if not p.ends_with(".hopstudio"):
			p += ".hopstudio"
		_write(p)
	pick_file(PROJECT_FILTER, done, FileDialog.FILE_MODE_SAVE_FILE, str(project.id) + ".hopstudio")


func _write(path: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		set_status("Could not save %s" % path, true)
		return
	f.store_string(JSON.stringify(project, "\t"))
	f.close()
	project_path = path
	dirty = false
	_update_title()
	set_status("Saved %s" % path.get_file())


func export_dialog() -> void:
	var v := validate()
	if not v.errors.is_empty():
		info("Fix these before exporting", _format_issues(v))
		return
	var done := func(p: String) -> void:
		if not p.ends_with(".zip"):
			p += ".zip"
		var err := LevelPackage.export_zip(project, p)
		if err.is_empty():
			set_status("Exported %s — send this file over!" % p.get_file())
			if not v.warnings.is_empty():
				info("Exported (with warnings)", _format_issues(v))
		else:
			info("Export failed", err)
	pick_file(ZIP_FILTER, done, FileDialog.FILE_MODE_SAVE_FILE, str(project.id) + ".zip")


func _reset_session() -> void:
	dirty = false
	_undo.clear()
	_peaks_cache.clear()
	AssetLoader.clear_cache()
	_update_title()
	refresh_all()


func _confirm_discard(then: Callable) -> void:
	if not dirty:
		then.call()
		return
	var d := ConfirmationDialog.new()
	d.dialog_text = "You have unsaved changes. Discard them?"
	d.ok_button_text = "Discard"
	add_child(d)
	d.confirmed.connect(then)
	d.visibility_changed.connect(func() -> void:
		if not d.visible:
			d.queue_free())
	d.popup_centered()


# --- Undo / dirty -----------------------------------------------------------

## Call before any structural edit so it can be undone.
func snapshot() -> void:
	_undo.append(JSON.stringify(project))
	if _undo.size() > 200:
		_undo.pop_front()
	mark_dirty()


func undo() -> void:
	if _undo.is_empty():
		set_status("Nothing to undo.")
		return
	project = normalize(JSON.parse_string(_undo.pop_back()))
	mark_dirty()
	refresh_all()
	set_status("Undone.")


func mark_dirty() -> void:
	if not dirty:
		dirty = true
		_update_title()


func _update_title() -> void:
	var file_name := project_path.get_file() if not project_path.is_empty() else "untitled"
	get_window().title = "Hop Studio — %s%s" % [file_name, " *" if dirty else ""]


func set_status(msg: String, error := false) -> void:
	_status.text = msg
	_status.add_theme_color_override("font_color", Color("ff6b6b") if error else Color(1, 1, 1, 0.75))


func refresh_all() -> void:
	for p in _pages:
		p.call("refresh")


func refresh_current() -> void:
	var p := _tabs.get_current_tab_control()
	if p:
		p.call("refresh")


func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo:
		return
	if is_previewing():
		if k.keycode == KEY_ESCAPE:
			close_preview()
		elif k.keycode in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER]:
			_preview_cutscene.call("advance")
		get_viewport().set_input_as_handled()
		return
	if k.ctrl_pressed and k.keycode == KEY_S:
		save()
		get_viewport().set_input_as_handled()
	elif k.ctrl_pressed and k.keycode == KEY_Z:
		undo()
		get_viewport().set_input_as_handled()


# --- Dialogs & helpers --------------------------------------------------------

func pick_file(filters: PackedStringArray, cb: Callable, mode := FileDialog.FILE_MODE_OPEN_FILE, default_name := "") -> void:
	var fd := FileDialog.new()
	fd.access = FileDialog.ACCESS_FILESYSTEM
	fd.file_mode = mode
	fd.filters = filters
	fd.use_native_dialog = true
	fd.size = Vector2i(1000, 650)
	if not default_name.is_empty():
		fd.current_file = default_name
	add_child(fd)
	fd.file_selected.connect(func(p: String) -> void:
		cb.call(p)
		fd.queue_free())
	fd.files_selected.connect(func(ps: PackedStringArray) -> void:
		cb.call(ps)
		fd.queue_free())
	fd.dir_selected.connect(func(p: String) -> void:
		cb.call(p)
		fd.queue_free())
	fd.canceled.connect(fd.queue_free)
	fd.popup_centered()


func info(title: String, text: String) -> void:
	var d := AcceptDialog.new()
	d.title = title
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(700, 0)
	d.add_child(l)
	add_child(d)
	d.visibility_changed.connect(func() -> void:
		if not d.visible:
			d.queue_free())
	d.popup_centered(Vector2i(760, 400))


func preview_audio(path: String) -> void:
	if _audio_preview.playing and _audio_preview_path == path:
		_audio_preview.stop()
		return
	var s := AssetLoader.audio(path)
	if s == null:
		set_status("Can't play %s" % path.get_file(), true)
		return
	_audio_preview_path = path
	_audio_preview.stream = s
	_audio_preview.play()


func clip_names() -> Array[String]:
	var out: Array[String] = []
	for k: String in project.clips:
		out.append(k)
	out.sort_custom(func(a: String, b: String) -> bool: return a.naturalnocasecmp_to(b) < 0)
	return out


func clip_stream(clip_name: String) -> AudioStream:
	return AssetLoader.audio(str(project.clips.get(clip_name, "")))


## The player's whole vocal take (null if not set).
func take_stream() -> AudioStream:
	var path := str(project.audio.get("player_full", ""))
	return null if path.is_empty() else AssetLoader.audio(path)


## What player note `n` of phrase `p` sings in game: [stream, start_sec, duration_sec],
## or [] for silence. Mirrors Chart (slice ends) + Stage._vocal_for.
func note_vocal(p: Dictionary, n: Dictionary) -> Array:
	var cl := str(n.get("clip", ""))
	if not cl.is_empty():
		var st := clip_stream(cl)
		if st != null:
			return [st, 0.0, st.get_length()]
	var take := take_stream()
	if take == null:
		return []
	var base := ChartTimeline.half_start(p, "response")
	var b0 := base + float(n.b)
	var b1 := base + float(p.length)
	var ln := float(n.get("len", 0.0))
	if ln > 0.0:
		b1 = b0 + ln
	else:
		for m: Dictionary in p.response:
			var mb := base + float(m.b)
			if mb > b0 + 0.0001 and mb < b1:
				b1 = mb
	b1 = maxf(b1, b0 + 0.125)
	return [take, b0 * spb() + float(project.get("offset", 0.0)) - float(project.get("vocal_preroll", Level.VOCAL_PREROLL)), (b1 - b0) * spb()]


func char_ids() -> Array[String]:
	var out: Array[String] = []
	for k: String in project.characters:
		out.append(k)
	return out


func spb() -> float:
	return 60.0 / maxf(1.0, float(project.bpm))


func wave_peaks(path: String) -> PackedFloat32Array:
	if path.is_empty():
		return PackedFloat32Array()
	if not _peaks_cache.has(path):
		_peaks_cache[path] = Waveform.peaks(AssetLoader.audio(path))
	return _peaks_cache[path]


# --- Cutscene preview -----------------------------------------------------------

func is_previewing() -> bool:
	return _preview_overlay != null


func preview_cutscene(data: Dictionary, from_step := 0) -> void:
	close_preview()
	_preview_overlay = ColorRect.new()
	(_preview_overlay as ColorRect).color = Color(0, 0, 0, 0.88)
	_preview_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_preview_overlay)

	var svc := SubViewportContainer.new()
	var sv := SubViewport.new()
	sv.size = Vector2i(1920, 1080)
	sv.audio_listener_enable_2d = true
	svc.add_child(sv)
	_preview_overlay.add_child(svc)
	var avail := size - Vector2(80, 150)
	var s := minf(avail.x / 1920.0, avail.y / 1080.0)
	svc.scale = Vector2(s, s)
	svc.position = Vector2((size.x - 1920.0 * s) * 0.5, 30)

	_preview_cutscene = (load("res://scripts/cutscene/cutscene.gd") as GDScript).new()
	_preview_cutscene.set("autostart", false)
	_preview_cutscene.set("accept_input", false)
	sv.add_child(_preview_cutscene)
	_preview_cutscene.connect("finished", close_preview)
	_preview_cutscene.call("play", data, project.characters, from_step)

	var bar := HBoxContainer.new()
	bar.position = Vector2(svc.position.x, 30 + 1080.0 * s + 16)
	bar.add_child(StudioUI.button("Advance  (Space / Enter / click)", func() -> void: _preview_cutscene.call("advance")))
	bar.add_child(StudioUI.button("Close  (Esc)", close_preview))
	_preview_overlay.add_child(bar)
	svc.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			_preview_cutscene.call("advance"))


func close_preview() -> void:
	if _preview_overlay:
		_preview_overlay.queue_free()
	_preview_overlay = null
	_preview_cutscene = null


# --- Validation ---------------------------------------------------------------------

func _check_file(path: String, what: String, errors: Array[String]) -> void:
	if not path.is_empty() and not path.begins_with("#") and not FileAccess.file_exists(path):
		errors.append("%s: file not found (%s)" % [what, path])


func validate() -> Dictionary:
	var errors: Array[String] = []
	var warnings: Array[String] = []
	var p := project
	if str(p.id).strip_edges().is_empty():
		errors.append("Song tab: level id is empty.")
	if float(p.bpm) <= 0.0:
		errors.append("Song tab: BPM must be above 0.")
	for role in ["teacher", "player"]:
		if not p.characters.has(str(p.roles.get(role, ""))):
			errors.append("Song tab: no character assigned as the %s." % role)
	for k: String in p.audio:
		_check_file(str(p.audio[k]), "Audio '%s'" % k, errors)
	if str(p.audio.instrumental).is_empty():
		warnings.append("No instrumental yet: the level will play with a metronome click.")
	# Bad / Terrible mixes crossfade against the normal one, so they must line up.
	var main := AssetLoader.audio(str(p.audio.get("instrumental", "")))
	for k in ["instrumental_bad", "instrumental_terrible"]:
		var alt := AssetLoader.audio(str(p.audio.get(k, "")))
		if alt == null:
			continue
		if main == null:
			warnings.append("Song tab: the %s instrumental is set but the normal one isn't." % k.trim_prefix("instrumental_").capitalize())
		elif absf(alt.get_length() - main.get_length()) > 0.25:
			warnings.append("Song tab: the %s instrumental is %.2fs long but the normal one is %.2fs. Bounce them the same length so they stay in sync." % [
				k.trim_prefix("instrumental_").capitalize(), alt.get_length(), main.get_length()])
	for k: String in p.clips:
		_check_file(str(p.clips[k]), "Clip '%s'" % k, errors)

	for cid: String in p.characters:
		var c: Dictionary = p.characters[cid]
		for e: String in c.portraits:
			_check_file(str(c.portraits[e]), "%s portrait '%s'" % [cid, e], errors)
		var vc: Dictionary = c.voice.get("clips", {})
		for v: String in vc:
			_check_file(str(vc[v]), "%s voice '%s'" % [cid, v], errors)
		if vc.size() < 5:
			warnings.append("%s: %d/5 vowel sounds set (the rest are synthesized)." % [cid, vc.size()])

	var phrases: Array = p.chart.phrases
	if phrases.is_empty():
		errors.append("Chart: no phrases yet.")
	var sorted := phrases.duplicate()
	sorted.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.start) < float(b.start))
	var used := {}
	var no_clip := 0
	for i in sorted.size():
		var ph: Dictionary = sorted[i]
		var st := float(ph.start)
		var L := float(ph.length)
		var bar := "Chart phrase at beat %s" % str(st)
		if i > 0:
			var prev: Dictionary = sorted[i - 1]
			if st < float(prev.start) + ChartTimeline.span(prev) - 0.001:
				errors.append("%s overlaps the phrase before it." % bar)
		if ph.notes.is_empty() and not ChartTimeline.is_solo(ph):  # solos can just be Binn rapping
			warnings.append("%s: teacher has no notes." % bar)
		if ph.response.is_empty() and not ChartTimeline.is_solo(ph):
			errors.append("%s: player has no notes." % bar)
		for lane in ["notes", "response"]:
			for n: Dictionary in ph[lane]:
				var lo := -ChartTimeline.PICKUP if lane == "response" else 0.0
				if float(n.b) < lo - 0.0001 or float(n.b) >= L:
					errors.append("%s: a note sits outside its half." % bar)
				var act := str(n.get("act", ""))
				if not act.is_empty() and not Actions.ACTIONS.has(act):
					warnings.append("%s: unknown move '%s' (the button pose plays instead)." % [bar, act])
		for n: Dictionary in ph.response:
			var cl := str(n.get("clip", ""))
			if cl.is_empty():
				no_clip += 1
			elif not p.clips.has(cl):
				errors.append("%s: player note uses clip '%s', which isn't in the clip list." % [bar, cl])
			else:
				used[cl] = true
	for sub: Dictionary in p.chart.subtitles:
		if str(sub.get("text", "")).strip_edges().is_empty():
			warnings.append("Subtitle at beat %s is empty." % str(sub.b))
	for sec: Dictionary in p.chart.sections:
		if str(sec.get("title", "")).strip_edges().is_empty():
			warnings.append("Step marker at beat %s has no title (no card will show)." % str(sec.b))
	if no_clip > 0 and str(p.audio.get("player_full", "")).is_empty():
		warnings.append("%d player notes have nothing to sing: add the player's whole take on the Song tab." % no_clip)
	for b: String in p.freestyle:
		for cl: Variant in p.freestyle[b]:
			if not p.clips.has(str(cl)):
				errors.append("Freestyle %s: clip '%s' isn't in the clip list." % [b, cl])
			used[str(cl)] = true
	var fs_acts: Dictionary = p.get("freestyle_acts", {})
	for act: String in fs_acts:
		for cl: Variant in fs_acts[act]:
			if not p.clips.has(str(cl)):
				errors.append("Freestyle for %s lines: clip '%s' isn't in the clip list." % [act, cl])
			used[str(cl)] = true
	var unused: Array[String] = []
	for k: String in p.clips:
		if not used.has(k):
			unused.append(k)
	if not unused.is_empty():
		warnings.append("Clips not used anywhere: %s" % ", ".join(unused))

	for sid: String in p.cutscenes:
		var cs: Dictionary = p.cutscenes[sid]
		_check_file(str(cs.get("bg", "")), "Cutscene '%s' background" % sid, errors)
		var steps: Array = cs.get("steps", [])
		for i in steps.size():
			var s: Dictionary = steps[i]
			for key in ["say", "enter", "exit"]:
				if s.has(key) and not p.characters.has(str(s[key])):
					errors.append("Cutscene '%s' line %d: unknown character '%s'." % [sid, i + 1, s[key]])
			if s.has("say") and str(s.get("text", "")).strip_edges().is_empty():
				warnings.append("Cutscene '%s' line %d is empty." % [sid, i + 1])
			if s.has("bg"):
				_check_file(str(s.bg), "Cutscene '%s' line %d background" % [sid, i + 1], errors)
	return {"errors": errors, "warnings": warnings}


func _format_issues(v: Dictionary) -> String:
	var out := ""
	if not v.errors.is_empty():
		out += "PROBLEMS:\n• " + "\n• ".join(v.errors) + "\n\n"
	if not v.warnings.is_empty():
		out += "WARNINGS:\n• " + "\n• ".join(v.warnings)
	return out if not out.is_empty() else "Everything looks good — ready to export!"


func show_validation() -> void:
	info("Level check", _format_issues(validate()))
