extends Node3D
## A playable stage for the current Level: diorama, teacher + player rigs,
## synced music stems, and the call-and-response loop.
##
## Player vocals: each response note plays its slice of the full take. Good hits
## (perfect/great) are snapped onto the exact beat; sloppier hits play raw at
## press time; wrong buttons warble; misses are silent. Freestyle presses pull
## from that button's freestyle clips (or its take slices), snapped to the half-beat.

enum State { TITLE, PLAYING, RESULTS }

var state := State.TITLE
var level: Level
var chart: Chart
var conductor: Conductor
var judge: Judge
var hud: Hud
var teacher: PaperRig
var player: PaperRig

var _teacher_notes: Array[Chart.Note] = []
var _teacher_next := 0
var _end_beat := 0.0
var _sfx := {}
var _vox: AudioStreamPlayer
var _vox_pb: AudioStreamPlaybackPolyphonic
const VOX_FADE := 0.02      ## fade-out at the end of each vocal slice (s)
var _scheduled: Array = []  # [song_time, vocal, pitch, aligned]
var _verse: AudioStream     # the player's full take (null = clips only)
var _player_notes: Array[Chart.Note] = []
var _voices: Array = []     # playing slices: {id, stop (song time), src_end}
var _join := {}             # the in-sync take slice playing now, for seamless joins
var _fs_next := {}
var _has_music := false
var _has_teacher_stem := false
var _failed := false
var stage_set: StageSet  ## the level's diorama (null = default meadow)
var _posed := false

# --- Camera director ----------------------------------------------------------
## Each shot: where the camera sits, what it looks at, field of view.
## Teacher stands at x=-1.7, player at x=+1.7.
const SHOTS := {
	"wide": {"pos": Vector3(0, 1.9, 10.5), "look": Vector3(0, 1.25, 0), "fov": 28.0},
	"two": {"pos": Vector3(3.9, 2.4, 7.4), "look": Vector3(-0.3, 1.2, 0), "fov": 30.0},
	"two_low": {"pos": Vector3(-3.6, 0.8, 7.0), "look": Vector3(0.4, 1.5, 0), "fov": 32.0},
	"teacher": {"pos": Vector3(0.3, 1.55, 5.0), "look": Vector3(-1.7, 1.35, 0), "fov": 34.0},
	"teacher_low": {"pos": Vector3(-3.3, 0.75, 4.3), "look": Vector3(-1.6, 1.5, 0), "fov": 38.0},
	"player": {"pos": Vector3(1.35, 1.1, 4.7), "look": Vector3(1.7, 1.5, 0.4), "fov": 40.0},
	"player_side": {"pos": Vector3(4.2, 1.8, 4.3), "look": Vector3(1.5, 1.5, 0.4), "fov": 38.0},
	"player_high": {"pos": Vector3(0.2, 3.1, 5.2), "look": Vector3(1.7, 1.3, 0.4), "fov": 40.0},
}
const CALL_SHOTS := ["teacher", "two", "teacher_low"]
const RESPONSE_SHOTS := ["player", "player_side", "player_high"]
const SOLO_SHOTS := ["teacher", "wide", "teacher_low", "two"]
const SHORT_SHOTS := ["two", "two_low", "wide"]

var _cam: Camera3D
var _cam_pos := Vector3.ZERO
var _cam_look := Vector3.ZERO
var _cam_fov := 30.0
var _shot_from := {}
var _shot_to := {}
var _shot_t := 1.0
var _shot_dur := 0.5
var _segment := ""


func _cut_to(shot: String, dur := 0.55) -> void:
	_shot_from = {"pos": _cam_pos, "look": _cam_look, "fov": _cam_fov}
	_shot_to = SHOTS[shot]
	_shot_t = 0.0
	_shot_dur = maxf(dur, 0.01)


func _update_camera(delta: float, beat: float) -> void:
	_shot_t = minf(1.0, _shot_t + delta / _shot_dur)
	var e := 1.0 - pow(1.0 - _shot_t, 3.0)  # swoop in, settle
	_cam_pos = (_shot_from.pos as Vector3).lerp(_shot_to.pos, e)
	_cam_look = (_shot_from.look as Vector3).lerp(_shot_to.look, e)
	_cam_fov = lerpf(_shot_from.fov, _shot_to.fov, e)
	# Slow drift on the beat so the paper keeps catching new angles.
	var drift := Vector3(sin(beat * PI * 0.25) * 0.35, sin(beat * PI * 0.5) * 0.06, cos(beat * PI * 0.25) * 0.15)
	_cam.position = _cam_pos + drift
	_cam.fov = _cam_fov
	_cam.look_at(_cam_look)


## Picks shots and who looks at whom for the current half-phrase.
func _direct(beat: float) -> void:
	# Follow the chart itself (not the judge, which lags while it scores late presses).
	var seg := "intro"
	var shot := "two"
	var dur := 0.8
	_performer = null
	for i in chart.phrases.size():
		var p := chart.phrases[i]
		if beat >= p.call_start - 0.25 and beat < p.end_beat - 0.25:
			var calling := beat < p.player_start() - 0.25
			_performer = teacher if calling else player
			if _dope_now and not p.solo:
				# Dope: Binn has stepped aside, so both halves are Hop's
				_performer = player
				seg = "%d_dope" % i
				shot = RESPONSE_SHOTS[i % RESPONSE_SHOTS.size()]
				dur = 0.5
			elif p.solo:
				# long teacher solos: a new angle every bar
				var n := floori((beat - p.call_start + 0.25) / 4.0)
				seg = "%d_solo_%d" % [i, n]
				shot = SOLO_SHOTS[n % SOLO_SHOTS.size()]
				dur = 0.7
			elif p.length < 3.0:
				# quick-fire one-worders: hold a two-shot across a pair of lines
				seg = "short_%d" % (i / 2)
				shot = SHORT_SHOTS[(i / 2) % SHORT_SHOTS.size()]
				dur = 0.6
			elif calling:
				seg = "%d_call" % i
				shot = CALL_SHOTS[i % CALL_SHOTS.size()]
				dur = 0.5
			else:
				seg = "%d_response" % i
				shot = RESPONSE_SHOTS[i % RESPONSE_SHOTS.size()]
				dur = 0.45
			break
	if seg == _segment:
		return
	_segment = seg
	_cut_to(shot, dur)


var _performer: PaperRig = null


static func _yaw_to(rig: Node3D, target: Vector3) -> float:
	var d := target - rig.global_position
	return rad_to_deg(atan2(d.x, d.z))


## Whoever is performing plays to the camera; the other one watches them.
func _aim_characters() -> void:
	for rig: PaperRig in [teacher, player]:
		var other: PaperRig = player if rig == teacher else teacher
		rig.face_yaw = _yaw_to(rig, _cam.global_position)  # keeps the paper from going edge-on
		if rig == _performer:
			rig.look_yaw = clampf(_yaw_to(rig, _cam.global_position), -55.0, 55.0) * 0.85
		elif _performer == null:
			rig.look_yaw = clampf(_yaw_to(rig, other.global_position), -60.0, 60.0) * 0.4
		else:
			rig.look_yaw = clampf(_yaw_to(rig, other.global_position), -60.0, 60.0) * 0.7


func _ready() -> void:
	if Game.level == null:
		Game.level = Level.load_dir(Game.DEFAULT_LEVEL)
	level = Game.level
	chart = level.chart
	for p in chart.phrases:
		_teacher_notes.append_array(p.teacher)
	_end_beat = chart.end_beat() + 1.0

	_build_world()
	var tpath := level.audio_path("teacher")
	if not tpath.is_empty():
		_teacher_env = VocalEnvelope.of(AssetLoader.audio(tpath))
	_build_sfx()
	conductor = Conductor.new()
	add_child(conductor)
	conductor.beat_hit.connect(_on_beat)
	judge = Judge.new()
	add_child(judge)
	judge.judged.connect(_on_judged)
	judge.freestyled.connect(_on_freestyled)
	judge.phrase_finished.connect(_on_phrase_finished)
	judge.failed.connect(_finish.bind(true))
	hud = Hud.new()
	add_child(hud)
	hud.show_title(chart.title)
	pause_menu = PauseMenu.new()
	add_child(pause_menu)
	pause_menu.retry_requested.connect(func() -> void: Game.goto(Game.STAGE_SCENE))
	pause_menu.quit_requested.connect(func() -> void: Game.goto(Game.MENU_SCENE))

	_vox = AudioStreamPlayer.new()
	_vox.bus = "Music"  # Hop's vocals are part of the song
	var poly := AudioStreamPolyphonic.new()
	poly.polyphony = 16
	_vox.stream = poly
	add_child(_vox)


func _rig_colors(role: String, outfit: String, skin: String) -> Array[Color]:
	var ph: Dictionary = level.character(role).get("placeholder", {})
	return [Color.from_string(str(ph.get("outfit", outfit)), Color(outfit)),
		Color.from_string(str(ph.get("skin", skin)), Color(skin))]


func _build_world() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("9fd3e0")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color.WHITE
	env.ambient_light_energy = 0.7
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, 25, 0)
	sun.shadow_enabled = true
	sun.light_energy = 0.8
	add_child(sun)

	_cam = Camera3D.new()
	add_child(_cam)
	_cam_pos = SHOTS.wide.pos
	_cam_look = SHOTS.wide.look
	_cam_fov = SHOTS.wide.fov
	_cut_to("wide", 0.01)

	stage_set = StageSet.make(str(level.data.get("set", "")))
	if stage_set:
		env.background_color = stage_set.background_color()
		stage_set.level = level
		add_child(stage_set)
	else:
		_build_meadow()

	teacher = _make_rig("teacher", "Teacher", "#e86f4f", "#ffd29c")
	teacher.position = Vector3(-1.7, 0, 0)
	add_child(teacher)
	teacher.face(1.0, true)

	player = _make_rig("player", "Player", "#4fa3e8", "#f2c08a")
	player.position = Vector3(1.7, 0, 0.4)
	add_child(player)
	player.face(-1.0, true)
	if stage_set:
		stage_set.teacher = teacher
		stage_set.player = player
		stage_set.build()


## The default set when a level names none: a sunny paper meadow.
func _build_meadow() -> void:
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(24, 10)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color("e8c48a")
	ground.material_override = gm
	add_child(ground)
	# Background flats, staggered in depth like a pop-up book.
	PlaceholderArt.flat(self, PlaceholderArt.card(1400, 260, Color("6fae5c"), 0.5), Vector3(0, 0, -3.5))
	for i in 6:
		var shade := Color("4f9a52").lightened(0.08 * (i % 3))
		PlaceholderArt.flat(self, PlaceholderArt.card(220 + 40 * (i % 3), 200 + 50 * (i % 2), shade, 0.5),
			Vector3(-6.5 + i * 2.6, 0, -2.2 + 0.35 * (i % 2)))
	PlaceholderArt.flat(self, PlaceholderArt.card(180, 180, Color("ffd34f"), 0.5), Vector3(4.2, 3.6, -3.8))
	for i in 3:
		PlaceholderArt.flat(self, PlaceholderArt.card(260, 110, Color.WHITE, 0.5), Vector3(-5.0 + i * 3.8, 3.4 + 0.4 * (i % 2), -3.6))


## The character's sliced art rig if it has one ("rig": "hop"), else a placeholder puppet.
func _make_rig(role: String, node_name: String, outfit: String, skin: String) -> PaperRig:
	var rig_id := str(level.character(role).get("rig", ""))
	if RigBuilder.exists(rig_id):
		var r := RigBuilder.build(rig_id, node_name)
		if r:
			return r
	var c := _rig_colors(role, outfit, skin)
	return PlaceholderArt.build_rig(node_name, c[0], c[1])


func _build_sfx() -> void:
	var defs := {
		"click": [1600.0, 0.025, 0.18, 0.0], "click_bar": [2200.0, 0.035, 0.3, 0.0],
		"miss": [110.0, 0.18, 0.4, 0.8],
	}
	var pitches := {"north": 784.0, "east": 659.0, "south": 523.0, "west": 587.0, "l": 440.0, "r": 494.0}
	for b: String in pitches:
		defs["teach_" + b] = [pitches[b], 0.12, 0.45, 0.5]
		defs["hit_" + b] = [pitches[b] * 2.0, 0.09, 0.4, 0.15]
	for key: String in defs:
		var d: Array = defs[key]
		var ap := AudioStreamPlayer.new()
		ap.bus = "Effects"
		ap.stream = Synth.blip(d[0], d[1], d[2], d[3])
		ap.max_polyphony = 4
		add_child(ap)
		_sfx[key] = ap


func _play(key: String) -> void:
	if _sfx.has(key):
		_sfx[key].play()


## Instrumental keys by rank (TERRIBLE, BAD, GOOD, DOPE). A missing
## "terrible" falls back to "bad", and a missing "bad" to the normal one.
const INST_BY_RANK := ["instrumental_terrible", "instrumental_bad", "instrumental", "instrumental"]
const INST_FADE := 0.35  ## seconds to crossfade between instrumentals

var _sync: AudioStreamSynchronized
var _teacher_env := PackedFloat32Array()  ## teacher stem loudness, for lip-sync
var _inst_index := {}     # audio key -> stream index in _sync
var _inst_vol := {}       # stream index -> current linear volume


## Instrumentals (normal / bad / terrible) + teacher vocals, all
## sample-locked together; only the instrumental for the current rank is heard.
func _song_stream() -> AudioStream:
	var stems: Array[AudioStream] = []
	_inst_index.clear()
	_inst_vol.clear()
	for key in ["instrumental", "instrumental_bad", "instrumental_terrible"]:
		var s := AssetLoader.audio(level.audio_path(key))
		if s != null:
			_inst_index[key] = stems.size()
			stems.append(s)
	var teach := AssetLoader.audio(level.audio_path("teacher"))
	_has_music = _inst_index.has("instrumental")
	_has_teacher_stem = teach != null
	_teacher_index = -1
	if teach:
		_teacher_index = stems.size()
		stems.append(teach)
	_sync = null
	if stems.is_empty():
		return null
	if stems.size() == 1:
		return stems[0]
	_sync = AudioStreamSynchronized.new()
	_sync.stream_count = stems.size()
	for i in stems.size():
		_sync.set_sync_stream(i, stems[i])
	var heard := _inst_for_rank(judge.rank if judge else Judge.Rank.BAD)
	for key: String in _inst_index:
		var i: int = _inst_index[key]
		_inst_vol[i] = 1.0 if key == heard else 0.0
		_sync.set_sync_stream_volume(i, linear_to_db(maxf(_inst_vol[i], 0.0001)))
	return _sync


## Which instrumental plays at a rank (falling back to what exists).
func _inst_for_rank(rank: int) -> String:
	for r in range(rank, Judge.Rank.DOPE + 1):
		if _inst_index.has(INST_BY_RANK[r]):
			return INST_BY_RANK[r]
	return "instrumental"


## Crossfade toward the current rank's instrumental.
func _update_inst_mix(delta: float) -> void:
	if _sync == null or _inst_index.size() < 2:
		return
	var heard := _inst_for_rank(judge.rank)
	for key: String in _inst_index:
		var i: int = _inst_index[key]
		var target := 1.0 if key == heard else 0.0
		var v: float = _inst_vol[i]
		if is_equal_approx(v, target):
			continue
		v = move_toward(v, target, delta / INST_FADE)
		_inst_vol[i] = v
		# equal-power curve so the swap doesn't dip in loudness
		_sync.set_sync_stream_volume(i, linear_to_db(maxf(sin(v * PI * 0.5), 0.0001)))


func _start() -> void:
	state = State.PLAYING
	conductor.bpm = chart.bpm
	conductor.lead_in_beats = chart.lead_in_beats
	conductor.offset_sec = chart.offset
	conductor.input_latency_sec = Game.input_offset_ms / 1000.0  # timing calibration (menu)
	conductor.start(_song_stream())
	judge.begin(chart, conductor)
	hud.start_play()
	_vox.play()
	_vox_pb = _vox.get_stream_playback() as AudioStreamPlaybackPolyphonic
	_verse = level.verse()
	_player_notes.clear()
	for p in chart.phrases:
		_player_notes.append_array(p.player)


func _finish(failed := false) -> void:
	if state != State.PLAYING:
		return
	state = State.RESULTS
	_failed = failed
	judge.active = false
	conductor.stop()
	_save_play_log("failed" if failed else "cleared")
	if not failed:
		Game.mark_cleared(level.get_id())
	for vc: Dictionary in _voices:
		_vox_pb.stop_stream(vc.id)
	_voices.clear()
	_scheduled.clear()
	_join = {}
	hud.set_subtitle("")
	var report := ReportCard.compute(judge, chart, level, failed)
	Game.record_result(level.get_id(), report)
	hud.show_results(judge, failed, report)
	_play_results_jingle(failed)
	_cut_to("two", 0.8)
	_performer = null
	if failed:
		player.pose("miss")
		player.set_mood("frown")


func _process(_delta: float) -> void:
	if state != State.PLAYING:
		var idle := Time.get_ticks_msec() / 1000.0 * chart.bpm / 60.0
		teacher.set_beat(idle)
		player.set_beat(idle)
		teacher.energy = 0.5
		player.energy = 0.5
		if state == State.RESULTS:
			_results_react(idle)
		_update_camera(_delta, idle)
		if stage_set:
			stage_set.beat = idle
			stage_set.tick(_delta)
		return
	_direct(conductor.song_beat())
	_update_camera(_delta, conductor.song_beat())
	_aim_characters()
	teacher.energy = 1.0
	player.energy = [0.6, 0.85, 1.0, 1.35][judge.rank]
	var now := conductor.now()
	for i in range(_scheduled.size() - 1, -1, -1):
		var s: Array = _scheduled[i]
		if now >= s[0]:
			_scheduled.remove_at(i)
			_start_voice(s[1], s[0], now - s[0], s[2], s[3])
	_update_voices(now)
	_update_inst_mix(_delta)
	_update_dope(_delta, conductor.song_beat())
	if not _teacher_env.is_empty() and not _dope_now:
		teacher.voice(VocalEnvelope.at(_teacher_env, conductor.song_time + chart.offset), _delta)

	var b := conductor.song_beat()
	teacher.set_beat(b)
	player.set_beat(b)
	if stage_set:
		stage_set.beat = b
		stage_set.progress = clampf(b / maxf(1.0, _end_beat), 0.0, 1.0)
		stage_set.tick(_delta)
	while _teacher_next < _teacher_notes.size() and _teacher_notes[_teacher_next].beat <= b:
		var n := _teacher_notes[_teacher_next]
		_teacher_next += 1
		if _dope_now:  # Binn has stepped aside: the line is yours
			continue
		if n.act.is_empty() or not teacher.act(n.act):
			teacher.pose(n.button)
		if stage_set:
			stage_set.on_note(n, "teacher", "")
		teacher.say(n.text)
		teacher.sing(0.25, n.text)
		if not _has_teacher_stem:
			_play("teach_" + n.button)
	while _section_next < chart.sections.size() and chart.sections[_section_next].beat <= b:
		hud.show_section(chart.sections[_section_next].title)
		if stage_set:
			stage_set.on_section(chart.sections[_section_next].title)
		_section_next += 1
	_tips(b)
	_update_subtitle(b)
	hud.bar.dope = _dope_now
	hud.update_play(b, judge.current_phrase(), judge)
	if b >= _end_beat:
		_finish()


var _section_next := 0


func _update_subtitle(b: float) -> void:
	for s in chart.subtitles:
		if b >= s.beat and b < s.beat + s.length:
			if _dope_now and s.who == "teacher":
				continue  # Binn is sitting this one out
			var col := Color.WHITE
			if s.who == "teacher" or s.who == "player":
				col = Color.from_string(str(level.character(s.who).get("color", "#ffffff")), Color.WHITE).lightened(0.65)
			hud.set_subtitle(s.text, col)
			return
	hud.set_subtitle("")


func _unhandled_input(event: InputEvent) -> void:
	if event.is_echo() or not event.is_pressed():
		return
	match state:
		State.TITLE:
			if _is_game_button(event):
				_start()
		State.RESULTS:
			if _is_game_button(event):
				if _failed:
					Game.goto(Game.STAGE_SCENE)
				else:
					Game.advance()
		State.PLAYING:
			if event.is_action_pressed("start") or event.is_action_pressed("skip"):
				pause_menu.open()
				get_viewport().set_input_as_handled()
				return
			for btn in InputSetup.BUTTONS:
				if event.is_action_pressed("btn_" + btn):
					if not level.has_clips():
						_play("hit_" + btn)
					_posed = false
					judge.on_button(btn)
					if not _posed:
						player.pose(btn)


func _is_game_button(event: InputEvent) -> bool:
	if event.is_action_pressed("start"):
		return true
	for btn in InputSetup.BUTTONS:
		if event.is_action_pressed("btn_" + btn):
			return true
	return false


## What a player note sings: [stream, start_in_stream, duration], or [] for
## silence. A note's own "clip" wins; otherwise it's the note's slice of the
## full take (from the note to the next player note, or its "len").
func _vocal_for(note: Chart.Note) -> Array:
	if not note.clip.is_empty():
		var c := level.clip(note.clip)
		if c != null:
			return [c, 0.0, c.get_length()]
	if _verse != null:
		var t0 := conductor.beat_to_time(note.beat)
		var t1 := conductor.beat_to_time(maxf(note.end_beat, note.beat + 0.125))
		return [_verse, t0 + chart.offset - level.vocal_preroll(), t1 - t0]
	return []


## Sing a vocal ([stream, start, duration]). With snap, it lands exactly on
## target_time: scheduled if we're early, started part-way through if late.
## Back-to-back on-time take slices just keep playing, so a clean run
## sounds exactly like the full take.
func _sing(v: Array, target_time: float, snap: bool, pitch := 1.0, lyric := "") -> void:
	if v.is_empty() or _vox_pb == null:
		return
	player.sing(v[2] / pitch, lyric)
	var aligned: bool = snap and pitch == 1.0 and v[0] == _verse \
		and absf(v[1] - (target_time + chart.offset)) < 0.002
	if aligned and _join_open(v[1]):
		_join.stop = target_time + v[2]
		_join.src_end = v[1] + v[2]
		return
	var now := conductor.now()
	if snap and target_time > now:
		_scheduled.append([target_time, v, pitch, aligned])
		return
	_start_voice(v, target_time if snap else now, now - target_time if snap else 0.0, pitch, aligned)


func _join_open(src_start: float) -> bool:
	return not _join.is_empty() and _vox_pb.is_stream_playing(_join.id) \
		and absf(_join.src_end - src_start) < 0.002


func _start_voice(v: Array, start_time: float, late: float, pitch: float, aligned: bool) -> void:
	if aligned and _join_open(v[1]):
		_join.stop = start_time + v[2]
		_join.src_end = v[1] + v[2]
		return
	late = clampf(late, 0.0, v[2])
	# One voice at a time: whatever Hop is still singing fades out fast
	# (VOX_FADE) as the new sound starts, so he never talks over himself.
	var cut := conductor.now() + VOX_FADE
	for old: Dictionary in _voices:
		if old.stop > cut:
			old.stop = cut
		if is_same(old, _join):
			_join = {}
	var id := _vox_pb.play_stream(v[0], v[1] + late * pitch, 0.0, pitch)
	if id == AudioStreamPlaybackPolyphonic.INVALID_ID:
		return
	var vc := {"id": id, "stop": start_time + v[2] / pitch, "src_end": v[1] + v[2], "fading": false}
	_voices.append(vc)
	if aligned:
		_join = vc


## Fade out and stop each slice at its end.
func _update_voices(now: float) -> void:
	for i in range(_voices.size() - 1, -1, -1):
		var vc: Dictionary = _voices[i]
		# In-sync take slices run on through the perfect window, so a
		# slightly late perfect on the next note still joins seamlessly.
		var left: float = vc.stop + (Judge.WINDOW_PERFECT if is_same(vc, _join) else 0.0) - now
		if left <= 0.0 or not _vox_pb.is_stream_playing(vc.id):
			_vox_pb.stop_stream(vc.id)
			_voices.remove_at(i)
			if is_same(_join, vc):
				_join = {}
		elif left < VOX_FADE:
			_vox_pb.set_stream_volume(vc.id, linear_to_db(maxf(left / VOX_FADE, 0.001)))
			vc.fading = true
		elif vc.fading:
			_vox_pb.set_stream_volume(vc.id, 0.0)
			vc.fading = false


func _on_beat(i: int) -> void:
	if state != State.PLAYING:
		return
	if i < 0:
		hud.flash_center(str(-i))
		_play("click_bar")
	elif i <= _end_beat and not _has_music:
		_play("click_bar" if i % chart.beats_per_bar == 0 else "click")


func _on_judged(note: Chart.Note, grade: String, _delta: float) -> void:
	hud.popup(grade.to_upper() + ("!" if grade == "perfect" else ""), Judge.GRADE_COLORS[grade])
	var v := _vocal_for(note)
	match grade:
		"perfect", "great":
			var pre := level.vocal_preroll() if not v.is_empty() and v[0] == _verse else 0.0
			_sing(v, conductor.beat_to_time(note.beat) - pre, true, 1.0, note.text)
			player.say(note.text)
		"ok", "sloppy":
			_sing(v, 0.0, false, 1.0, note.text)
		"wrong":
			_sing(v, 0.0, false, 0.8, note.text)
	if v.is_empty() and grade != "miss":
		player.sing(0.2, note.text)
	if grade in ["miss", "wrong"]:
		player.pose("miss")
		player.set_mood("frown", 0.8)
		_play("miss")
		_posed = true
	elif not note.act.is_empty() and player.act(note.act):
		_posed = true
	if stage_set:
		stage_set.on_note(note, "player", grade)


func _on_freestyled(btn: String, on_beat: bool) -> void:
	hud.bar.add_mark((conductor.now() - conductor.input_latency_sec) / conductor.sec_per_beat(), on_beat)
	# Pool: the current line's cleaning move's words (level "freestyle_acts"),
	# else the button's freestyle clips, else slices of the take charted on
	# this button (any button as a last resort).
	var pool: Array = []
	var key := btn
	var act := _current_act()
	var names: Array = level.data.get("freestyle_acts", {}).get(act, []) if not act.is_empty() else []
	if names.is_empty():
		names = level.freestyle_pool(btn)
	else:
		key = "act:" + act
	for cn: Variant in names:
		var c := level.clip(str(cn))
		if c != null:
			# clips are cut a hair ahead of the word, like the take: start them early
			pool.append([c, 0.0, c.get_length(), level.vocal_preroll()])
	if pool.is_empty() and _verse != null:
		for n in _player_notes:
			if n.button == btn and n.clip.is_empty():
				pool.append(_vocal_for(n))
		if pool.is_empty():
			for n in _player_notes:
				pool.append(_vocal_for(n))
	if not pool.is_empty():
		var i: int = _fs_next.get(key, 0)
		_fs_next[key] = i + 1
		# land the riff on the 8th (or 16th) it was played against
		var now_t := conductor.now() - conductor.input_latency_sec
		var spb := conductor.sec_per_beat()
		var target := roundf(now_t / (spb * 0.5)) * spb * 0.5
		if absf(now_t - target) > Judge.FREESTYLE_WINDOW:
			target = roundf(now_t / (spb * 0.25)) * spb * 0.25
		var v: Array = pool[i % pool.size()]
		_sing(v.slice(0, 3), target - (float(v[3]) if v.size() > 3 else 0.0), on_beat)
		_last_freestyle = v[0]
	if on_beat:
		hud.popup("FREESTYLE!", Judge.RANK_COLORS[Judge.Rank.DOPE])


func _on_phrase_finished(_acc: float, old_rank: int, new_rank: int) -> void:
	if stage_set:
		stage_set.on_rank(old_rank, new_rank)
	if new_rank > old_rank:
		player.spin()
	elif new_rank < old_rank:
		player.set_mood("startled" if player.faces.has("startled") else "frown", 1.5)
	if new_rank != old_rank:
		hud.flash_center(("RANK UP!  " if new_rank > old_rank else "RANK DOWN  ") + Judge.RANK_NAMES[new_rank],
			Judge.RANK_COLORS[new_rank])
	elif new_rank == Judge.Rank.DOPE and judge.dope_warning:
		hud.flash_center("KEEP IT UP!", Judge.RANK_COLORS[Judge.Rank.DOPE])
		teacher.say("Stay on it!")


# --- Play logs -----------------------------------------------------------------------

var _log_saved := false


## Saves every press and line result of this play as JSON, for reviewing a
## run: res://play_logs/ when running from the project, user://logs/ in an
## exported build.
func _save_play_log(result: String) -> void:
	if _log_saved or judge == null or judge.play_log.is_empty():
		return
	_log_saved = true
	var dir := "user://logs" if OS.has_feature("template") else "res://play_logs"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	if dir.begins_with("res://") and not FileAccess.file_exists(dir.path_join(".gdignore")):
		FileAccess.open(dir.path_join(".gdignore"), FileAccess.WRITE).close()
	var stamp := Time.get_datetime_string_from_system().replace(":", "-").replace("T", "_")
	var path := dir.path_join("%s_%s.json" % [level.get_id(), stamp])
	var data := {
		"level": level.get_id(), "title": level.get_title(), "played": Time.get_datetime_string_from_system(),
		"result": result, "final_mode": Judge.RANK_NAMES[judge.rank], "score": judge.score,
		"counts": judge.counts, "max_combo": judge.max_combo,
		"bpm": chart.bpm, "offset": chart.offset, "input_latency_sec": conductor.input_latency_sec,
		"audio_output_latency_sec": snappedf(AudioServer.get_output_latency(), 0.0001),
		"events": judge.play_log,
	}
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(data, "\t"))
		f.close()
		print("Play log saved: ", ProjectSettings.globalize_path(path))


func _exit_tree() -> void:
	if state == State.PLAYING:
		_save_play_log("quit")


# --- Dope: the teacher steps aside -------------------------------------------------

const TEACHER_HOME := Vector3(-1.7, 0, 0)
const TEACHER_ASIDE := Vector3(-3.5, 0, -1.4)   ## by the reading table, out of Hop's way
const TEACHER_STEM_FADE := 0.3

var _dope_now := false        ## Dope, and not in one of Binn's solos
var _teacher_index := -1      ## teacher stem's index in _sync
var _teacher_vol := 1.0


func _in_solo(beat: float) -> bool:
	for p in chart.phrases:
		if beat >= p.call_start - 0.25 and beat < p.end_beat - 0.25:
			return p.solo
	return false


## While Dope, Binn steps aside and goes quiet (his calls drop out of the mix),
## so the whole line is the player's to freestyle. He comes back for his
## solos, and when the player drops out of Dope.
func _update_dope(delta: float, beat: float) -> void:
	var dope := judge.is_dope() and not _in_solo(beat)
	if dope != _dope_now:
		_dope_now = dope
		_segment = ""  # re-pick the shot
		if dope:
			teacher.say("Take it!")
			teacher.pose("north")
		else:
			teacher.pose("south")
	# walk (well, hop) aside or back
	var target := TEACHER_ASIDE if _dope_now else TEACHER_HOME
	teacher.position = teacher.position.lerp(target, 1.0 - exp(-delta * 5.0))
	if _dope_now:
		teacher.energy = 0.7  # nodding along from the side
	# fade his vocal stem
	if _sync and _teacher_index >= 0:
		var goal := 0.0 if _dope_now else 1.0
		if not is_equal_approx(_teacher_vol, goal):
			_teacher_vol = move_toward(_teacher_vol, goal, delta / TEACHER_STEM_FADE)
			_sync.set_sync_stream_volume(_teacher_index, linear_to_db(maxf(_teacher_vol, 0.0001)))


# --- Pause --------------------------------------------------------------------------

var pause_menu: PauseMenu


## Clicking away from the game mid-song pauses it.
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and state == State.PLAYING and pause_menu:
		pause_menu.open()


# --- Results reaction ---------------------------------------------------------------

var _results_beat := -1


## On the results screen Hop reacts on the beat: cheers for Good/Dope, a
## nervous shuffle for Bad, a slump for Terrible or a fail. Binn nods along.
func _results_react(beat: float) -> void:
	var whole := floori(beat)
	if whole == _results_beat:
		return
	_results_beat = whole
	if _failed or judge.rank == Judge.Rank.TERRIBLE:
		if whole % 2 == 0:
			player.pose("miss")
		player.energy = 0.25
	elif judge.rank == Judge.Rank.BAD:
		player.pose("west" if whole % 2 == 0 else "east")
		player.energy = 0.45
	else:
		player.act("cheer")
		player.energy = 1.2 if judge.rank == Judge.Rank.DOPE else 0.9
		if judge.rank == Judge.Rank.DOPE and whole % 4 == 0:
			player.spin()
	if not _failed and whole % 2 == 0:
		teacher.pose("south")


# --- First-play tips ----------------------------------------------------------------

var _freestyle_tip_at := -1.0


## One-time tips: how to freestyle (partway into the first lesson), and what
## Dope means (the first time you get there). Shown once ever, then remembered.
func _tips(b: float) -> void:
	if _freestyle_tip_at < 0.0:
		# a few lines into the first step, so the basics have sunk in
		var first := chart.sections[0].beat if not chart.sections.is_empty() else 0.0
		_freestyle_tip_at = first + 10.0
	if b >= _freestyle_tip_at and _freestyle_tip_at > -2.0:
		_freestyle_tip_at = -3.0  # done for this play
		if Game.first_time_tip("freestyle"):
			hud.show_tip("TIP: tap extra buttons ON THE BEAT between notes to FREESTYLE.\nFreestyle well to go DOPE!", 6.0)
	if judge.is_dope() and Game.first_time_tip("dope"):
		Game.first_time_tip("freestyle")  # found it on their own: no need to explain freestyle
		hud.show_tip("DOPE! Binn's stepping aside: the whole line is yours.\nAny buttons, just keep it on the beat!", 5.0)


## The results jingle, once, as the report card comes in: results.ogg after
## a clear, fail.ogg after a fail. A level can use its own with
## "audio": {"results": "...", "fail": "..."}.
const RESULTS_JINGLE := "res://assets/mus/results.ogg"
const FAIL_JINGLE := "res://assets/mus/fail.ogg"


func _play_results_jingle(failed: bool) -> void:
	var path := level.audio_path("fail" if failed else "results")
	var s := AssetLoader.audio(path if not path.is_empty() else (FAIL_JINGLE if failed else RESULTS_JINGLE))
	if s == null:
		return
	var ap := AudioStreamPlayer.new()
	ap.bus = "Music"
	ap.stream = s
	add_child(ap)
	ap.play()


var _last_freestyle: AudioStream  ## the clip the last freestyle press sang (for tests/logs)


## The cleaning move of the line being played right now ("" if none).
func _current_act() -> String:
	var p := judge.current_phrase()
	if p == null:
		return ""
	for n in p.player:
		if not n.act.is_empty():
			return n.act
	for n in p.teacher:
		if not n.act.is_empty():
			return n.act
	return ""
