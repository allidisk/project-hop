class_name SongPage
extends ScrollContainer
## Song tab: level info, cast roles, music stems, the player's vocal chops,
## and freestyle pools.

var _box: VBoxContainer
var _clip_list: ItemList


func _ready() -> void:
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var m := MarginContainer.new()
	m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + side, 14)
	add_child(m)
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 10)
	m.add_child(_box)


static func _p() -> Dictionary:
	return Studio.instance.project


static func _setter(key: String, as_int := false) -> Callable:
	return func(v: Variant) -> void:
		_p()[key] = int(v) if as_int else v
		Studio.instance.mark_dirty()


static func _sub_setter(group: String, key: String) -> Callable:
	return func(v: Variant) -> void:
		_p()[group][key] = v
		Studio.instance.mark_dirty()


func refresh() -> void:
	StudioUI.clear(_box)
	var s := Studio.instance
	var p := s.project

	_box.add_child(StudioUI.header("Level"))
	var g := StudioUI.grid(_box)
	StudioUI.row(g, "Title", StudioUI.line(str(p.title), _setter("title")))
	StudioUI.row(g, "Level id", StudioUI.line(str(p.id), _setter("id"), "short_name_no_spaces"))
	StudioUI.row(g, "BPM", StudioUI.spin(20, 400, 0.01, float(p.bpm), _setter("bpm")))
	StudioUI.row(g, "Beats per bar", StudioUI.spin(1, 12, 1, float(p.beats_per_bar), _setter("beats_per_bar", true)))
	StudioUI.row(g, "Beat 1 starts at", StudioUI.spin(-10, 60, 0.001, float(p.offset), _setter("offset"), " s"))
	StudioUI.row(g, "Count-in", StudioUI.spin(0, 16, 1, float(p.lead_in), _setter("lead_in", true), " beats"))
	_box.add_child(StudioUI.hint("\"Beat 1 starts at\" = how many seconds into the audio files the first beat lands. Check it against the waveform on the Chart tab."))

	_box.add_child(HSeparator.new())
	_box.add_child(StudioUI.header("Cast"))
	var g2 := StudioUI.grid(_box)
	var ids := s.char_ids()
	StudioUI.row(g2, "Teacher", StudioUI.option(ids, str(p.roles.get("teacher", "")), _sub_setter("roles", "teacher")))
	StudioUI.row(g2, "Player", StudioUI.option(ids, str(p.roles.get("player", "")), _sub_setter("roles", "player")))
	_box.add_child(StudioUI.hint("Characters are created and edited on the Characters tab."))

	_box.add_child(HSeparator.new())
	_box.add_child(StudioUI.header("Music stems"))
	_box.add_child(StudioUI.hint("Bounce every stem from the same start point so they line up. WAV files show a waveform on the Chart tab; OGG files are smaller."))
	var g3 := StudioUI.grid(_box)
	for pair: Array in [["instrumental", "Instrumental (Good & Dope)"], ["instrumental_bad", "Instrumental: Bad (optional)"],
			["instrumental_terrible", "Instrumental: Terrible (optional)"],
			["teacher", "Teacher vocals"], ["player_full", "Player vocals (whole take)"]]:
		var fr := FileRow.new(str(p.audio.get(pair[0], "")), "audio")
		fr.changed.connect(_sub_setter("audio", pair[0]))
		StudioUI.row(g3, pair[1], fr)
	_box.add_child(StudioUI.hint("The instrumental follows the player's mode: Good and Dope use the main one, Bad and Terrible use theirs. They play in lockstep and crossfade when the mode changes, so bounce them from the same start point at the same length. Leave Terrible empty to reuse Bad, or both empty to keep one mix."))
	_box.add_child(StudioUI.hint("The player's whole take, bounced from the same start point as the other stems. Each player note sings its own slice of it, from that note up to the next one, so there's nothing to chop."))

	_box.add_child(HSeparator.new())
	_box.add_child(StudioUI.header("Extra vocal clips (optional)"))
	_box.add_child(StudioUI.hint("Only for sounds that aren't in the take, like ad-libs for freestyle or an alternate line. The file name becomes the clip name. A player note can swap one in on the Chart tab."))
	StudioUI.hbox(_box, [
		StudioUI.button("Add clips…", func() -> void: s.pick_file(Studio.AUDIO_FILTER, _add_clips, FileDialog.FILE_MODE_OPEN_FILES)),
		StudioUI.button("Add folder…", func() -> void: s.pick_file(PackedStringArray(), _add_folder, FileDialog.FILE_MODE_OPEN_DIR)),
		StudioUI.button("▶ Play", _play_selected),
		StudioUI.button("Remove", _remove_selected),
		StudioUI.button("Remove all", _remove_all),
	])
	_clip_list = ItemList.new()
	_clip_list.custom_minimum_size.y = 240
	_clip_list.max_columns = 4
	_clip_list.same_column_width = true
	_clip_list.fixed_column_width = 260
	_clip_list.item_activated.connect(func(_i: int) -> void: _play_selected())
	_box.add_child(_clip_list)
	_fill_clips()

	_box.add_child(HSeparator.new())
	_box.add_child(StudioUI.header("Freestyle pools"))
	_box.add_child(StudioUI.hint("What plays when the player presses a button between chart notes (comma-separated extra clip names, in rotation). Leave a button empty to reuse slices of the take that were charted on that button."))
	var g4 := StudioUI.grid(_box)
	for b in Studio.BUTTONS:
		var pool: Array = p.freestyle.get(b, [])
		var parts := PackedStringArray()
		for c: Variant in pool:
			parts.append(str(c))
		StudioUI.row(g4, Studio.BUTTON_NAMES[b], StudioUI.line(", ".join(parts), _freestyle_setter(b), "empty = slices of the take"))


static func _freestyle_setter(btn: String) -> Callable:
	return func(t: String) -> void:
		var out: Array = []
		for part in t.split(","):
			var n := part.strip_edges()
			if not n.is_empty():
				out.append(n)
		_p().freestyle[btn] = out
		Studio.instance.mark_dirty()


func _fill_clips() -> void:
	_clip_list.clear()
	var s := Studio.instance
	for clip_name in s.clip_names():
		var path := str(s.project.clips[clip_name])
		var st := s.clip_stream(clip_name)
		var txt := "%s   (%.2fs)" % [clip_name, st.get_length()] if st else "%s   (missing!)" % clip_name
		var i := _clip_list.add_item(txt)
		_clip_list.set_item_metadata(i, clip_name)
		_clip_list.set_item_tooltip(i, path)


func _add_clips(paths: PackedStringArray) -> void:
	Studio.instance.snapshot()
	for path in paths:
		_p().clips[path.get_file().get_basename()] = path
	_fill_clips()
	Studio.instance.set_status("Added %d clips." % paths.size())


func _add_folder(dir: String) -> void:
	var found := PackedStringArray()
	for f in DirAccess.get_files_at(dir):
		if f.get_extension().to_lower() in ["wav", "ogg", "mp3"]:
			found.append(dir.path_join(f))
	if found.is_empty():
		Studio.instance.set_status("No audio files in that folder.", true)
		return
	_add_clips(found)


func _selected_clip() -> String:
	var sel := _clip_list.get_selected_items()
	return "" if sel.is_empty() else str(_clip_list.get_item_metadata(sel[0]))


func _play_selected() -> void:
	var c := _selected_clip()
	if not c.is_empty():
		Studio.instance.preview_audio(str(_p().clips[c]))


func _remove_selected() -> void:
	var c := _selected_clip()
	if c.is_empty():
		return
	Studio.instance.snapshot()
	_p().clips.erase(c)
	_fill_clips()


func _remove_all() -> void:
	Studio.instance.snapshot()
	_p().clips.clear()
	_fill_clips()
