extends Node
## Game flow: the loaded level and what plays next (intro cutscene -> stage
## -> outro cutscene -> next story song / freeplay), settings, the three save
## slots, and the menu music that keeps playing across menu screens.

const LEVELS_DIR := "res://levels"
const DEFAULT_LEVEL := "res://levels/overnight"
const MENU_SCENE := "res://scenes/main_menu.tscn"
const SAVE_SELECT_SCENE := "res://scenes/save_select.tscn"
const FREEPLAY_SCENE := "res://scenes/freeplay.tscn"
const OPTIONS_SCENE := "res://scenes/options.tscn"
const STAGE_SCENE := "res://scenes/stage.tscn"
const CUTSCENE_SCENE := "res://scenes/cutscene.tscn"
const CALIBRATION_SCENE := "res://scenes/calibration.tscn"
const DEMO_NOTICE_SCENE := "res://scenes/demo_notice.tscn"
const DEMO_THANKS_SCENE := "res://scenes/demo_thanks.tscn"

## Early access demo build: shows the disclaimer at launch, the demo labels
## on the title screen, a small watermark on every screen, and a thank-you
## card after the story song. Set false for the full game.
const DEMO := true
const VERSION := "0.1"
const WORKING_TITLE := "Project Hop"
const DEMO_LABEL := "Early Access Demo v" + VERSION

## The story, in order. NEW starts the first; clearing one unlocks the next.
const CAMPAIGN := ["res://levels/overnight"]

## Menu music (also the timing calibration beat): an 8-beat loop.
const MENU_MUSIC := "res://assets/mus/menubeat.ogg"
## Tempo and first-beat time of the menu music (Hop dances to these).
const MENU_MUSIC_BPM := 110.0
const MENU_MUSIC_FIRST_BEAT := 0.0191

const SETTINGS_PATH := "user://settings.cfg"

var level: Level
## Timing calibration: how early (-) or late (+) the player taps, on average,
## in ms. Press times are shifted by this so hits line up with the music.
var input_offset_ms := 0.0
var cutscene_data: Dictionary = {}
var _queue: Array = []
var _music: AudioStreamPlayer
var _wipe: PaperWipe
var _music_loops := 0
var _music_last := 0.0


func _ready() -> void:
	_make_buses()
	load_settings()
	load_saves()
	_music = AudioStreamPlayer.new()
	_music.volume_db = -3.0
	_music.bus = "Music"
	add_child(_music)
	_wipe = PaperWipe.new()
	add_child(_wipe)
	if DEMO:
		_add_watermark()
		if not _is_tool_run():
			DisplayServer.window_set_title("%s (working title) - %s" % [WORKING_TITLE, DEMO_LABEL])


## Music (song stems, vocals, menu music) and Effects (hit sounds, UI blips,
## dialogue voices) each get their own volume, under Master.
func _make_buses() -> void:
	for bus_name in ["Music", "Effects"]:
		if AudioServer.get_bus_index(bus_name) == -1:
			AudioServer.add_bus()
			var i := AudioServer.bus_count - 1
			AudioServer.set_bus_name(i, bus_name)
			AudioServer.set_bus_send(i, "Master")


func list_levels() -> Array[String]:
	var out: Array[String] = []
	for d in DirAccess.get_directories_at(LEVELS_DIR):
		var path := LEVELS_DIR.path_join(d)
		if FileAccess.file_exists(path.path_join("level.json")):
			out.append(path)
	return out


# --- Flow ------------------------------------------------------------------------

## "story" (from a save slot: on to the next song) or "freeplay" (back to the list).
var play_mode := "story"


func play_level(l: Level, mode := "story") -> void:
	stop_menu_music()
	level = l
	play_mode = mode
	_queue.clear()
	if l.cutscenes.has("intro") and mode == "story":
		_queue.append(["cutscene", "intro"])
	_queue.append(["stage"])
	if l.cutscenes.has("outro") and mode == "story":
		_queue.append(["cutscene", "outro"])
	advance()


## Story mode for a save: its next uncleared song (or the last one if all clear).
func play_story(slot: int) -> void:
	set_active(slot)
	var next: String = CAMPAIGN[CAMPAIGN.size() - 1]
	for path: String in CAMPAIGN:
		if not path.get_file() in active_save().get("cleared", []):
			next = path
			break
	var l := Level.load_dir(next)
	if l:
		play_level(l, "story")


func advance() -> void:
	if _queue.is_empty():
		if play_mode == "freeplay":
			goto(FREEPLAY_SCENE)
			return
		# story: straight on to the next song once this one is cleared
		var i := CAMPAIGN.find(level.dir) if level else -1
		if i >= 0 and i + 1 < CAMPAIGN.size() and level.get_id() in active_save().get("cleared", []):
			var nl := Level.load_dir(CAMPAIGN[i + 1])
			if nl:
				play_level(nl, "story")
				return
		# end of the demo's story: say thanks (only after a clear)
		if DEMO and i == CAMPAIGN.size() - 1 and level.get_id() in active_save().get("cleared", []):
			goto(DEMO_THANKS_SCENE)
			return
		goto(MENU_SCENE)
		return
	var step: Array = _queue.pop_front()
	if step[0] == "cutscene":
		cutscene_data = level.cutscenes.get(step[1], {})
		goto(CUTSCENE_SCENE)
	else:
		goto(STAGE_SCENE)


## Changes scene behind a paper wipe.
func goto(scene: String) -> void:
	if _wipe == null or _is_tool_run():
		get_tree().change_scene_to_file.call_deferred(scene)
		return
	_wipe.to_scene(scene)


func open_calibration() -> void:
	goto(CALIBRATION_SCENE)


# --- Save slots --------------------------------------------------------------------
# user://saves.json holds three slots. A slot is {} when empty, else:
# {name, created, last_played, cleared: [level ids], tips_seen: [...],
#  songs: {level id: {plays, clears, best_score, best_grade, best_accuracy,
#                     best_combo, best_dope_lines, perfects, last_played, best_date}}}

const SAVES_PATH := "user://saves.json"
const SLOT_COUNT := 3
const NAME_MAX := 10
const GRADE_ORDER := "SABCDF"

var saves: Array = [{}, {}, {}]
## The save being played (-1 = none: freeplay as a guest, nothing is kept).
var active_slot := -1
var _guest_tips: Array = []


func load_saves() -> void:
	saves = [{}, {}, {}]
	active_slot = -1
	if FileAccess.file_exists(SAVES_PATH):
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(SAVES_PATH))
		if d is Dictionary:
			var list: Array = d.get("slots", [])
			for i in mini(list.size(), SLOT_COUNT):
				if list[i] is Dictionary:
					saves[i] = list[i]
			active_slot = int(d.get("last_slot", -1))
	if not slot_used(active_slot):
		active_slot = -1


func save_saves() -> void:
	var f := FileAccess.open(SAVES_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"slots": saves, "last_slot": active_slot}, "\t"))


func slot_used(i: int) -> bool:
	return i >= 0 and i < SLOT_COUNT and not saves[i].is_empty()


func create_slot(i: int, slot_name: String) -> void:
	var now := Time.get_datetime_string_from_system(false, true)
	saves[i] = {"name": slot_name.strip_edges().left(NAME_MAX), "created": now, "last_played": now,
		"cleared": [], "tips_seen": [], "songs": {}}
	active_slot = i
	save_saves()


func delete_slot(i: int) -> void:
	saves[i] = {}
	if active_slot == i:
		active_slot = -1
	save_saves()


func set_active(i: int) -> void:
	active_slot = i if slot_used(i) else -1
	if active_slot >= 0:
		saves[active_slot]["last_played"] = Time.get_datetime_string_from_system(false, true)
	save_saves()


func active_save() -> Dictionary:
	return saves[active_slot] if slot_used(active_slot) else {}


func active_name() -> String:
	return str(active_save().get("name", "GUEST"))


func has_progress() -> bool:
	for s: Dictionary in saves:
		if not s.is_empty():
			return true
	return false


func mark_cleared(level_id: String) -> void:
	var s := active_save()
	if s.is_empty():
		return
	if not level_id in s.cleared:
		s.cleared.append(level_id)
		save_saves()


## True the first time a tip is asked for on this save (and remembers it).
func first_time_tip(tip: String) -> bool:
	var s := active_save()
	var seen: Array = s.get("tips_seen", []) if not s.is_empty() else _guest_tips
	if tip in seen:
		return false
	seen.append(tip)
	if not s.is_empty():
		s["tips_seen"] = seen
		save_saves()
	return true


## Records a finished run (a ReportCard.compute dict) into the active save.
func record_result(level_id: String, r: Dictionary) -> void:
	var s := active_save()
	if s.is_empty():
		return
	var songs: Dictionary = s.get("songs", {})
	var st: Dictionary = songs.get(level_id, {"plays": 0, "clears": 0, "best_score": 0, "best_grade": "",
		"best_accuracy": 0.0, "best_combo": 0, "best_dope_lines": 0, "perfects": 0, "last_played": "", "best_date": ""})
	var now := Time.get_datetime_string_from_system(false, true)
	st.plays = int(st.plays) + 1
	if not r.failed:
		st.clears = int(st.clears) + 1
		if str(st.best_grade).is_empty() or GRADE_ORDER.find(r.grade) < GRADE_ORDER.find(st.best_grade):
			st.best_grade = r.grade
	if int(r.score) > int(st.best_score):
		st.best_score = int(r.score)
		st.best_date = now
	st.best_accuracy = maxf(float(st.best_accuracy), float(r.accuracy))
	st.best_combo = maxi(int(st.best_combo), int(r.max_combo))
	st.best_dope_lines = maxi(int(st.best_dope_lines), int(r.dope_lines))
	st.perfects = int(st.perfects) + int(r.counts.get("perfect", 0))
	st.last_played = now
	songs[level_id] = st
	s["songs"] = songs
	s["last_played"] = now
	save_saves()


## Every save's stats for a song: [{slot, name, stats}], best score first.
func song_scores(level_id: String) -> Array:
	var out: Array = []
	for i in SLOT_COUNT:
		var st: Dictionary = saves[i].get("songs", {}).get(level_id, {})
		if not st.is_empty():
			out.append({"slot": i, "name": str(saves[i].name), "stats": st})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.stats.best_score) > int(b.stats.best_score))
	return out


# --- Settings --------------------------------------------------------------------

## Window sizes offered in Options (the game renders at 1920x1080 and scales).
const RESOLUTIONS := [Vector2i(1280, 720), Vector2i(1600, 900), Vector2i(1920, 1080), Vector2i(2560, 1440), Vector2i(3840, 2160)]
## Frame-rate choices: 0 = V-Sync (match the monitor), -1 = unlimited.
const FRAME_RATES := [0, 30, 60, 120, 144, 240, -1]
const VOLUME_STEPS := 10

var resolution := Vector2i(1280, 720)
var frame_rate := 0
## Volumes in steps of 10% (0..VOLUME_STEPS), by bus name.
var volume := {"Master": 10, "Music": 8, "Effects": 8}


func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) == OK:
		input_offset_ms = float(cfg.get_value("timing", "input_offset_ms", 0.0))
		resolution = cfg.get_value("video", "resolution", resolution)
		frame_rate = int(cfg.get_value("video", "frame_rate", frame_rate))
		for b: String in volume:
			volume[b] = clampi(int(cfg.get_value("audio", b.to_lower(), volume[b])), 0, VOLUME_STEPS)
		var fs := bool(cfg.get_value("video", "fullscreen", false))
		if fs and not _is_tool_run():
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		else:
			_apply_resolution()
	_apply_frame_rate()
	for b: String in volume:
		_apply_volume(b)


func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH)  # keep any other sections
	cfg.set_value("timing", "input_offset_ms", input_offset_ms)
	if cfg.has_section("progress"):
		cfg.erase_section("progress")  # progress lives in the save slots now
	cfg.set_value("video", "fullscreen", is_fullscreen())
	cfg.set_value("video", "resolution", resolution)
	cfg.set_value("video", "frame_rate", frame_rate)
	for b: String in volume:
		cfg.set_value("audio", b.to_lower(), volume[b])
	cfg.save(SETTINGS_PATH)


func set_resolution(size: Vector2i) -> void:
	resolution = size
	_apply_resolution()
	save_settings()


func _apply_resolution() -> void:
	if is_fullscreen() or DisplayServer.get_name() == "headless" or _is_tool_run():
		return
	var screen := DisplayServer.window_get_current_screen()
	var usable := DisplayServer.screen_get_usable_rect(screen)
	var size := Vector2i(mini(resolution.x, usable.size.x), mini(resolution.y, usable.size.y))
	DisplayServer.window_set_size(size)
	DisplayServer.window_set_position(usable.position + (usable.size - size) / 2)


## Hop Studio and the command-line tools share this project; they keep their own window.
func _is_tool_run() -> bool:
	if OS.get_environment("HOP_WINDOW_TEST") == "1":
		return false
	for a in OS.get_cmdline_args():
		if "tools/" in a or a.ends_with(".gd"):
			return true
	return false


func set_frame_rate(fps: int) -> void:
	frame_rate = fps
	_apply_frame_rate()
	save_settings()


func _apply_frame_rate() -> void:
	if frame_rate == 0:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED)
		Engine.max_fps = 0
	else:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		Engine.max_fps = maxi(frame_rate, 0)


func frame_rate_name(fps: int) -> String:
	return "V-SYNC" if fps == 0 else ("UNLIMITED" if fps < 0 else "%d FPS" % fps)


func set_volume(bus_name: String, steps: int) -> void:
	volume[bus_name] = clampi(steps, 0, VOLUME_STEPS)
	_apply_volume(bus_name)
	save_settings()


func _apply_volume(bus_name: String) -> void:
	var i := AudioServer.get_bus_index(bus_name)
	if i == -1:
		return
	var v := float(volume[bus_name]) / VOLUME_STEPS
	AudioServer.set_bus_mute(i, v <= 0.0)
	AudioServer.set_bus_volume_db(i, linear_to_db(maxf(v, 0.0001)))


func is_fullscreen() -> bool:
	return DisplayServer.window_get_mode() in [DisplayServer.WINDOW_MODE_FULLSCREEN, DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN]


func set_fullscreen(on: bool) -> void:
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if on else DisplayServer.WINDOW_MODE_WINDOWED)
	if not on:
		_apply_resolution()
	save_settings()


# --- Menu music --------------------------------------------------------------------

## Starts the looping menu music (keeps going if it's already playing).
func play_menu_music() -> void:
	if _music.playing:
		return
	var s: AudioStream = load(MENU_MUSIC)
	if s == null:
		return
	s = s.duplicate()
	if "loop" in s:
		s.set("loop", true)
	_music.stream = s
	_music_loops = 0
	_music_last = 0.0
	_music.play()


func stop_menu_music() -> void:
	_music.stop()


## The menu music's beat right now (as heard), for dancing along.
func menu_beat() -> float:
	if not _music.playing or _music.stream == null:
		return Time.get_ticks_msec() / 1000.0 * MENU_MUSIC_BPM / 60.0
	var pos := _music.get_playback_position()
	if pos < _music_last - 1.0:
		_music_loops += 1
	_music_last = pos
	var t := _music_loops * _music.stream.get_length() + pos + AudioServer.get_time_since_last_mix() - AudioServer.get_output_latency()
	return (t - MENU_MUSIC_FIRST_BEAT) * MENU_MUSIC_BPM / 60.0


## A small, always-on corner note so screenshots and videos of the demo carry
## the disclaimer too.
var _watermark: CanvasLayer


## Hide the demo watermark (e.g. over the studio splashes); no-op outside the demo.
func show_watermark(on: bool) -> void:
	if _watermark:
		_watermark.visible = on


func _add_watermark() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 90  # above the HUD and pause menu, under the paper wipe
	add_child(layer)
	_watermark = layer
	var l := Label.new()
	l.text = "EARLY DEMO v%s  ·  not final" % VERSION
	l.add_theme_font_size_override("font_size", 20)
	l.add_theme_color_override("font_color", Color(1, 1, 1, 0.6))
	l.add_theme_color_override("font_outline_color", Color(0.1, 0.07, 0.05, 0.6))
	l.add_theme_constant_override("outline_size", 6)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	l.size = Vector2(900, 32)
	l.position = Vector2(1920 - 900 - 22, 1080 - 32 - 12)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(l)
