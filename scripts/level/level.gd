class_name Level
extends RefCounted
## One playable level, loaded from a folder containing level.json plus its
## assets (the same layout as an exported Hop Studio .zip).
##
## level.json (format 1):
## { "format": 1, "id": "overnight", "title": "...", "bpm": 96, "offset": 0.0,
##   "lead_in": 4, "beats_per_bar": 4,
##   "audio": {"instrumental": "audio/instrumental.ogg", "instrumental_bad": "...", "instrumental_terrible": "...",
##             "teacher": "...", "player_full": "..."},   # optional mixes for the Bad and Terrible modes
##   (audio.player_full = the player's whole take; each player note plays its slice)
##   "clips": {"yeah": "clips/yeah.wav"},          # optional extra clips (ad-libs)
##   "freestyle": {"north": ["yeah"], ...},        # clip names per button (empty = reuse take slices)
##   "freestyle_acts": {"sweep": ["sweep_1", ...]}, # clip names per cleaning move (wins over per-button)
##   "characters": {"hop": {...}}, "roles": {"teacher": "kiki", "player": "hop"},
##   "cutscenes": {"intro": {"bg": "#9fd3e0", "steps": [...]}, "outro": {...}},
##   "chart": {"phrases": [...]} }
## Paths are relative to the level folder (res:// and absolute paths also work).

var dir := ""
var data: Dictionary = {}
var chart: Chart
var characters: Dictionary = {}
var cutscenes: Dictionary = {}
var roles: Dictionary = {}


static func load_dir(level_dir: String) -> Level:
	var f := FileAccess.open(level_dir.path_join("level.json"), FileAccess.READ)
	if f == null:
		push_error("No level.json in %s" % level_dir)
		return null
	var d: Variant = JSON.parse_string(f.get_as_text())
	if typeof(d) != TYPE_DICTIONARY:
		push_error("level.json is not a JSON object: %s" % level_dir)
		return null
	return from_dict(d, level_dir)


static func from_dict(d: Dictionary, base_dir: String) -> Level:
	var l := Level.new()
	l.dir = base_dir
	l.data = resolve_paths(d.duplicate(true), base_dir)
	l.chart = Chart.from_dict(l.data, l.data.get("chart", {}))
	l.characters = l.data.get("characters", {})
	l.cutscenes = l.data.get("cutscenes", {})
	l.roles = l.data.get("roles", {"teacher": "teacher", "player": "player"})
	return l


func get_id() -> String:
	return str(data.get("id", dir.get_file()))


func get_title() -> String:
	return str(data.get("title", "Untitled"))


func audio_path(key: String) -> String:
	return str(data.get("audio", {}).get(key, ""))


## True when the player has recorded vocals of any kind (take or clips).
func has_clips() -> bool:
	return verse() != null or not data.get("clips", {}).is_empty()


## The player's full vocal take, recorded in sync with the instrumental.
## Player notes play slices of it; no chopping needed.
func verse() -> AudioStream:
	var p := audio_path("player_full")
	return null if p.is_empty() else AssetLoader.audio(p)


func clip(clip_name: String) -> AudioStream:
	if clip_name.is_empty():
		return null
	var p := str(data.get("clips", {}).get(clip_name, ""))
	return null if p.is_empty() else AssetLoader.audio(p)


func freestyle_pool(btn: String) -> Array:
	return data.get("freestyle", {}).get(btn, [])


func character(role: String) -> Dictionary:
	return characters.get(str(roles.get(role, "")), {})


static func abs_path(p: String, base: String) -> String:
	if p.is_empty() or p.begins_with("#") or p.begins_with("res://") or p.begins_with("user://") \
			or p.is_absolute_path():
		return p
	return base.path_join(p)


## Rewrites every asset path in a level dict to be absolute (in place).
static func resolve_paths(d: Dictionary, base: String) -> Dictionary:
	var audio: Dictionary = d.get("audio", {})
	for k: String in audio:
		audio[k] = abs_path(str(audio[k]), base)
	var clips: Dictionary = d.get("clips", {})
	for k: String in clips:
		clips[k] = abs_path(str(clips[k]), base)
	var chars: Dictionary = d.get("characters", {})
	for cid: String in chars:
		var c: Dictionary = chars[cid]
		var portraits: Dictionary = c.get("portraits", {})
		for e: String in portraits:
			portraits[e] = abs_path(str(portraits[e]), base)
		var voice: Dictionary = c.get("voice", {})
		var vc: Variant = voice.get("clips")
		if vc is Dictionary:
			for v: String in vc:
				vc[v] = abs_path(str(vc[v]), base)
		elif vc is String:
			voice["clips"] = abs_path(vc, base)
	var scenes: Dictionary = d.get("cutscenes", {})
	for sid: String in scenes:
		var cs: Dictionary = scenes[sid]
		if cs.has("bg"):
			cs["bg"] = abs_path(str(cs["bg"]), base)
		for st: Dictionary in cs.get("steps", []):
			if st.has("bg"):
				st["bg"] = abs_path(str(st["bg"]), base)
	return d


const VOCAL_PREROLL := 0.02

## Take slices start this many seconds before their note, so the front of
## each word (which often lands just ahead of the beat) isn't clipped.
func vocal_preroll() -> float:
	return float(data.get("vocal_preroll", VOCAL_PREROLL))
