extends Node
## Game flow: the loaded level and what plays next
## (intro cutscene -> stage -> outro cutscene -> level select), settings,
## saved progress, and the menu music that keeps playing across menu screens.

const LEVELS_DIR := "res://levels"
const DEFAULT_LEVEL := "res://levels/warmup"
const MENU_SCENE := "res://scenes/main_menu.tscn"
const LEVEL_SELECT_SCENE := "res://scenes/menu.tscn"
const OPTIONS_SCENE := "res://scenes/options.tscn"
const STAGE_SCENE := "res://scenes/stage.tscn"
const CUTSCENE_SCENE := "res://scenes/cutscene.tscn"
const CALIBRATION_SCENE := "res://scenes/calibration.tscn"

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
## Level ids the player has cleared.
var cleared: Array[String] = []
## One-time tips already shown ("freestyle", "dope").
var tips_seen: Array[String] = []
var cutscene_data: Dictionary = {}
var _queue: Array = []
var _music: AudioStreamPlayer
var _wipe: PaperWipe
var _music_loops := 0
var _music_last := 0.0


func _ready() -> void:
	_make_buses()
	load_settings()
	_music = AudioStreamPlayer.new()
	_music.volume_db = -3.0
	_music.bus = "Music"
	add_child(_music)
	_wipe = PaperWipe.new()
	add_child(_wipe)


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

func play_level(l: Level) -> void:
	stop_menu_music()
	level = l
	_queue.clear()
	if l.cutscenes.has("intro"):
		_queue.append(["cutscene", "intro"])
	_queue.append(["stage"])
	if l.cutscenes.has("outro"):
		_queue.append(["cutscene", "outro"])
	advance()


func new_game() -> void:
	var l := Level.load_dir(CAMPAIGN[0])
	if l:
		play_level(l)


func advance() -> void:
	if _queue.is_empty():
		goto(LEVEL_SELECT_SCENE)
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


# --- Progress --------------------------------------------------------------------

func mark_cleared(level_id: String) -> void:
	if not level_id in cleared:
		cleared.append(level_id)
		save_settings()


## True the first time a tip is asked for (and remembers it).
func first_time_tip(tip: String) -> bool:
	if tip in tips_seen:
		return false
	tips_seen.append(tip)
	save_settings()
	return true


func has_progress() -> bool:
	return not cleared.is_empty()


## Campaign levels the player can pick: everything cleared plus the next one.
func unlocked_campaign() -> Array[String]:
	var out: Array[String] = []
	for path: String in CAMPAIGN:
		out.append(path)
		if not path.get_file() in cleared:
			break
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
		cleared.assign(cfg.get_value("progress", "cleared", []))
		tips_seen.assign(cfg.get_value("progress", "tips_seen", []))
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
	cfg.set_value("progress", "cleared", cleared)
	cfg.set_value("progress", "tips_seen", tips_seen)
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
