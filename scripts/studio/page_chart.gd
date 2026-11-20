class_name ChartPage
extends VBoxContainer
## Chart tab: toolbar, timeline, inspector, synced playback and tap-recording.

const SNAPS := {"1/1 beat": 1, "1/2 beat": 2, "1/3 (triplets)": 3, "1/4 beat": 4, "1/6 beat": 6, "1/8 beat": 8}
const LETTERS := ["N", "E", "S", "W", "L", "R"]
const PITCHES := {"north": 784.0, "east": 659.0, "south": 523.0, "west": 587.0, "l": 440.0, "r": 494.0}

var snap := 4
var palette := "south"
var phrase_len := 4.0
var block_type := "pair"  # "pair" (call & response) | "solo" (teacher only)
var _sub_label: Label
var record := false
var playing := false
const MIX_NAMES := {"Good": "instrumental", "Bad": "instrumental_bad", "Terrible": "instrumental_terrible"}
var inst_mix := "instrumental"
var hear := {"instrumental": true, "teacher": true, "player_full": false, "clips": true, "metronome": false}

var timeline: ChartTimeline
var _inspector: VBoxContainer
var _time_label: Label
var _play_btn: Button
var _palette_btns := {}
var _stems: AudioStreamPlayer
var _stem_keys: Array[String] = []
var _fx: AudioStreamPlayer
var _fx_pb: AudioStreamPlaybackPolyphonic
var _click: AudioStream
var _click_bar: AudioStream
var _blips := {}
var _play_t0 := 0.0
var _play_usec := 0
var _audio_started := false
var _last_beat := 0.0


func _ready() -> void:
	add_theme_constant_override("separation", 6)
	var tb := StudioUI.hbox(self)
	_play_btn = StudioUI.button("▶ Play", toggle_play, "Space")
	_play_btn.custom_minimum_size.x = 100
	tb.add_child(_play_btn)
	tb.add_child(StudioUI.button("⏮", func() -> void: seek(0.0), "Back to beat 1 (Home)"))
	_time_label = StudioUI.label("", 16)
	_time_label.custom_minimum_size.x = 290
	tb.add_child(_time_label)
	tb.add_child(VSeparator.new())
	tb.add_child(StudioUI.label("Snap"))
	tb.add_child(StudioUI.option(SNAPS.keys(), "1/4 beat", func(t: String) -> void:
		snap = SNAPS[t]
		timeline.queue_redraw()))
	tb.add_child(StudioUI.label("New block"))
	var kinds := {"Call & response": "pair", "Teacher solo": "solo"}
	var kind_opt := StudioUI.option(kinds.keys(), "Call & response", func(t: String) -> void: block_type = kinds[t])
	kind_opt.tooltip_text = "What clicking the Phrases row adds. A teacher solo has no player half and isn't scored."
	tb.add_child(kind_opt)
	tb.add_child(StudioUI.spin(1, 64, 1, phrase_len, func(v: float) -> void: phrase_len = v, " beats"))
	tb.add_child(VSeparator.new())
	tb.add_child(StudioUI.label("Button"))
	var group := ButtonGroup.new()
	for i in Studio.BUTTONS.size():
		var b: String = Studio.BUTTONS[i]
		var pb := Button.new()
		pb.toggle_mode = true
		pb.button_group = group
		pb.text = " %s " % LETTERS[i]
		pb.focus_mode = Control.FOCUS_NONE
		pb.tooltip_text = "%s — key %d" % [Studio.BUTTON_NAMES[b], i + 1]
		pb.add_theme_color_override("font_color", ButtonGlyph.COLORS[b])
		pb.add_theme_color_override("font_pressed_color", Color.WHITE)
		pb.pressed.connect(set_palette.bind(b))
		_palette_btns[b] = pb
		tb.add_child(pb)

	var tb2 := StudioUI.hbox(self)
	var rec := CheckButton.new()
	rec.text = "Record taps"
	rec.focus_mode = Control.FOCUS_NONE
	rec.tooltip_text = "While playing, game controls (WASD/arrows/QE or a controller) drop notes on the snap grid."
	rec.toggled.connect(func(on: bool) -> void: record = on)
	tb2.add_child(rec)
	tb2.add_child(VSeparator.new())
	tb2.add_child(StudioUI.label("Hear:"))
	for pair: Array in [["instrumental", "Instrumental"], ["teacher", "Teacher"], ["player_full", "Whole take"], ["clips", "Player notes"], ["metronome", "Click"]]:
		var cb := CheckBox.new()
		cb.text = pair[1]
		cb.button_pressed = hear[pair[0]]
		cb.focus_mode = Control.FOCUS_NONE
		cb.toggled.connect(func(on: bool) -> void:
			hear[pair[0]] = on
			_apply_volumes())
		tb2.add_child(cb)
	var mix_opt := StudioUI.option(MIX_NAMES.keys(), "Good", func(v: String) -> void:
		inst_mix = MIX_NAMES[v]
		_apply_volumes())
	mix_opt.tooltip_text = "Which instrumental to hear: Good (also used for Dope), Bad or Terrible. A missing one falls back like it does in game."
	tb2.add_child(mix_opt)
	tb2.add_child(VSeparator.new())
	tb2.add_child(StudioUI.button("Zoom −", func() -> void: _zoom(1.0 / 1.4)))
	tb2.add_child(StudioUI.button("Zoom +", func() -> void: _zoom(1.4)))
	_sub_label = StudioUI.label("", 16, Color("ffd34f"))
	_sub_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sub_label.clip_text = true
	_sub_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	tb2.add_child(_sub_label)

	var split := HSplitContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(split)
	timeline = ChartTimeline.new()
	timeline.page = self
	timeline.custom_minimum_size = Vector2(600, 380)
	split.add_child(timeline)
	timeline.selection_changed.connect(_build_inspector)
	timeline.seek_requested.connect(seek)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.x = 380
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	split.add_child(scroll)
	_inspector = VBoxContainer.new()
	_inspector.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_inspector.add_theme_constant_override("separation", 10)
	scroll.add_child(_inspector)

	add_child(StudioUI.hint("Click the Steps / Phrases / Subtitles rows to add · click a lane to add a note · drag to move (drag a subtitle's right end to resize) · right-click deletes · Alt+←/→ nudges · Ctrl+wheel zooms · middle-drag pans · Space plays · 1–6 pick the button."))

	_stems = AudioStreamPlayer.new()
	add_child(_stems)
	_fx = AudioStreamPlayer.new()
	var poly := AudioStreamPolyphonic.new()
	poly.polyphony = 24
	_fx.stream = poly
	add_child(_fx)
	_click = Synth.blip(1600.0, 0.025, 0.25)
	_click_bar = Synth.blip(2200.0, 0.035, 0.35)
	for b: String in PITCHES:
		_blips[b] = Synth.blip(PITCHES[b], 0.1, 0.4, 0.4)
	set_palette("south")


func _proj() -> Dictionary:
	return Studio.instance.project


func refresh() -> void:
	stop()
	timeline.waves.clear()
	for trip: Array in [["instrumental", "Instrumental", Color("9fd3e0")], ["teacher", "Teacher vox", ChartTimeline.CALL_COL],
			["player_full", "Full verse", ChartTimeline.RESP_COL]]:
		var peaks := Studio.instance.wave_peaks(str(_proj().audio.get(trip[0], "")))
		if not peaks.is_empty():
			timeline.waves.append({"label": trip[1], "peaks": peaks, "color": Color(trip[2], 0.85)})
	timeline.clear_selection()
	_update_time()


func set_palette(b: String) -> void:
	palette = b
	_palette_btns[b].button_pressed = true


func _zoom(f: float) -> void:
	var mid := timeline.x_beat(timeline.size.x * 0.5)
	timeline.px_per_beat = clampf(timeline.px_per_beat * f, 8.0, 640.0)
	timeline.scroll_beat = mid - (timeline.size.x * 0.5 - ChartTimeline.GUTTER) / timeline.px_per_beat
	timeline.queue_redraw()


# --- Playback -------------------------------------------------------------------

func _song_stream() -> AudioStream:
	_stem_keys.clear()
	var streams: Array[AudioStream] = []
	for key in ["instrumental", "instrumental_bad", "instrumental_terrible", "teacher", "player_full"]:
		var s := AssetLoader.audio(str(_proj().audio.get(key, "")))
		if s:
			streams.append(s)
			_stem_keys.append(key)
	if streams.is_empty():
		return null
	var sync := AudioStreamSynchronized.new()
	sync.stream_count = streams.size()
	for i in streams.size():
		sync.set_sync_stream(i, streams[i])
	return sync


func _apply_volumes() -> void:
	var sync := _stems.stream as AudioStreamSynchronized
	if sync == null:
		return
	# Only one instrumental at a time: the chosen mix, falling back like the game.
	var inst := inst_mix
	if inst == "instrumental_terrible" and not "instrumental_terrible" in _stem_keys:
		inst = "instrumental_bad"
	if inst == "instrumental_bad" and not "instrumental_bad" in _stem_keys:
		inst = "instrumental"
	for i in _stem_keys.size():
		var key := _stem_keys[i]
		var on: bool = hear.instrumental and key == inst if key.begins_with("instrumental") else hear[key]
		sync.set_sync_stream_volume(i, 0.0 if on else -80.0)


func toggle_play() -> void:
	if playing:
		stop()
	else:
		play_from(timeline.playhead)


func play_from(beat: float) -> void:
	stop()
	if record:
		Studio.instance.snapshot()  # one undo step for the whole take
	_stems.stream = _song_stream()
	_apply_volumes()
	_play_t0 = beat * Studio.instance.spb()
	_play_usec = Time.get_ticks_usec()
	_audio_started = false
	_try_start_audio(_play_t0)
	_fx.play()
	_fx_pb = _fx.get_stream_playback() as AudioStreamPlaybackPolyphonic
	_last_beat = beat - 0.0001
	playing = true
	_play_btn.text = "■ Stop"


func _try_start_audio(t: float) -> void:
	if _audio_started or _stems.stream == null:
		return
	var at := t + float(_proj().offset)
	if at >= 0.0:
		_stems.play(at)
		_audio_started = true


func stop() -> void:
	if not playing:
		return
	_stems.stop()
	_fx.stop()
	_slices.clear()
	playing = false
	_play_btn.text = "▶ Play"
	timeline.queue_redraw()


func current_time() -> float:
	return _play_t0 + (Time.get_ticks_usec() - _play_usec) / 1000000.0


func seek(beat: float) -> void:
	timeline.playhead = beat
	if playing:
		play_from(beat)
	_update_time()
	timeline.queue_redraw()


func _process(_delta: float) -> void:
	_stop_slices()
	if not playing:
		return
	var t := current_time()
	_try_start_audio(t)
	var b := t / Studio.instance.spb()
	_trigger(_last_beat, b)
	_last_beat = b
	timeline.playhead = b
	if b > timeline.x_beat(timeline.size.x - 80.0) or b < timeline.scroll_beat:
		timeline.scroll_beat = b - 1.0
	timeline.queue_redraw()
	_update_time()
	var caption := ""
	for sub: Dictionary in _proj().chart.subtitles:
		if b >= float(sub.b) and b < float(sub.b) + float(sub.len):
			caption = "“%s”" % str(sub.text)
	_sub_label.text = caption
	var end_beat := 0.0
	for p: Dictionary in _proj().chart.phrases:
		end_beat = maxf(end_beat, float(p.start) + ChartTimeline.span(p))
	if b > end_beat + 8.0 and (not _audio_started or not _stems.playing):
		stop()


func _trigger(a: float, b: float) -> void:
	if _fx_pb == null:
		return
	var bpb := int(_proj().get("beats_per_bar", 4))
	if hear.metronome:
		for i in range(floori(a) + 1, floori(b) + 1):
			_fx_pb.play_stream(_click_bar if posmod(i, bpb) == 0 else _click)
	var teacher_audible: bool = hear.teacher and "teacher" in _stem_keys
	for p: Dictionary in _proj().chart.phrases:
		for lane in ["notes", "response"]:
			var base := ChartTimeline.half_start(p, lane)
			for n: Dictionary in p[lane]:
				var nb := base + float(n.b)
				if nb <= a or nb > b:
					continue
				if lane == "response" and hear.clips:
					_play_vocal(Studio.instance.note_vocal(p, n), _blips[str(n.btn)])
				elif lane == "notes" and not teacher_audible:
					_fx_pb.play_stream(_blips[str(n.btn)])


## Clicking a note plays what it would sound like.
func audition(n: Dictionary, lane: String) -> void:
	if playing:
		return
	if _fx_pb == null or not _fx.playing:
		_fx.play()
		_fx_pb = _fx.get_stream_playback() as AudioStreamPlaybackPolyphonic
	var p: Variant = timeline.phrase_of_note(n)
	_play_vocal(Studio.instance.note_vocal(p, n) if lane == "response" and p != null else [], _blips[str(n.btn)])


var _slices: Array = []  # [playback id, stop at msec]


## Plays a note's vocal ([stream, start, duration], like the game) or the fallback blip.
func _play_vocal(v: Array, fallback: AudioStream) -> void:
	if v.is_empty():
		_fx_pb.play_stream(fallback)
		return
	var id := _fx_pb.play_stream(v[0], v[1])
	_slices.append([id, Time.get_ticks_msec() + int(v[2] * 1000.0)])


func _stop_slices() -> void:
	if _fx_pb == null:
		return
	var t := Time.get_ticks_msec()
	for i in range(_slices.size() - 1, -1, -1):
		if t >= _slices[i][1]:
			_fx_pb.stop_stream(_slices[i][0])
			_slices.remove_at(i)


func _update_time() -> void:
	var b := timeline.playhead
	var bpb := int(_proj().get("beats_per_bar", 4))
	var t := b * Studio.instance.spb()
	_time_label.text = "bar %d · beat %.2f · %d:%06.3f" % [floori(b / bpb) + 1, fposmod(b, bpb) + 1.0,
		int(t / 60.0), fposmod(t, 60.0)]


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or Studio.instance.is_previewing():
		return
	if event is InputEventKey and event.pressed and not event.is_echo():
		var k := (event as InputEventKey).keycode
		if k == KEY_SPACE:
			toggle_play()
			get_viewport().set_input_as_handled()
			return
		if k == KEY_HOME:
			seek(0.0)
			get_viewport().set_input_as_handled()
			return
		if k >= KEY_1 and k <= KEY_6 and not record:
			set_palette(Studio.BUTTONS[k - KEY_1])
			get_viewport().set_input_as_handled()
			return
	if record and playing and event.is_pressed() and not event.is_echo():
		for b in Studio.BUTTONS:
			if event.is_action_pressed("btn_" + b):
				_record_tap(b)
				get_viewport().set_input_as_handled()
				return


func _record_tap(btn: String) -> void:
	var t := current_time() - AudioServer.get_output_latency()
	var beat := timeline.snap_beat(t / Studio.instance.spb())
	var p: Variant = timeline.phrase_at(beat)
	if p == null:
		Studio.instance.set_status("Tap at beat %.2f is outside every phrase — add phrases first." % beat, true)
		return
	var lane := "notes" if beat < float(p.start) + float(p.length) else "response"
	timeline.add_note(lane, beat, btn, false)
	_fx_pb.play_stream(_blips[btn])


# --- Clips ------------------------------------------------------------------------

func auto_assign() -> void:
	var names := Studio.instance.clip_names()
	if names.is_empty():
		Studio.instance.set_status("No clips yet — add them on the Song tab.", true)
		return
	Studio.instance.snapshot()
	timeline.sort_all()
	var i := 0
	var total := 0
	for p: Dictionary in _proj().chart.phrases:
		for n: Dictionary in p.response:
			total += 1
			n["clip"] = names[i] if i < names.size() else ""
			i += 1
	var msg := "Assigned %d clips in order." % mini(total, names.size())
	if total > names.size():
		msg += " %d player notes have no clip left." % (total - names.size())
	elif names.size() > total:
		msg += " %d clips are left over (use them for freestyle?)." % (names.size() - total)
	Studio.instance.set_status(msg)
	timeline.queue_redraw()
	_build_inspector()


# --- Inspector ------------------------------------------------------------------------

func _changed() -> void:
	Studio.instance.mark_dirty()
	timeline.queue_redraw()


func _build_inspector() -> void:
	StudioUI.clear(_inspector)
	match timeline.sel_kind:
		"note":
			_note_form(timeline.sel_phrase, timeline.sel_lane, timeline.sel_note)
		"phrase":
			_phrase_form(timeline.sel_phrase)
		"section":
			_section_form(timeline.sel_item)
		"subtitle":
			_subtitle_form(timeline.sel_item)
		_:
			_summary_form()


func _section_form(sec: Dictionary) -> void:
	_inspector.add_child(StudioUI.header("Step"))
	_inspector.add_child(StudioUI.hint("A title card pops up on screen when the song reaches this beat."))
	var g := StudioUI.grid(_inspector)
	StudioUI.row(g, "Title", StudioUI.line(str(sec.get("title", "")), func(t: String) -> void:
		sec["title"] = t
		_changed()))
	StudioUI.row(g, "At beat", StudioUI.spin(-64, 100000, 1.0 / snap, float(sec.b), func(v: float) -> void:
		sec["b"] = v
		timeline.sort_all()
		_changed()))
	_inspector.add_child(StudioUI.button("Delete step", timeline.delete_selected))


func _subtitle_form(sub: Dictionary) -> void:
	_inspector.add_child(StudioUI.header("Subtitle"))
	var te := TextEdit.new()
	te.text = str(sub.get("text", ""))
	te.placeholder_text = "The line as it's sung or spoken"
	te.custom_minimum_size.y = 90
	te.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	te.text_changed.connect(func() -> void:
		sub["text"] = te.text
		_changed())
	_inspector.add_child(te)
	var g := StudioUI.grid(_inspector)
	StudioUI.row(g, "Who", StudioUI.option(["teacher", "player", "(nobody)"], str(sub.get("who", "")) if not str(sub.get("who", "")).is_empty() else "(nobody)",
		func(v: String) -> void:
			sub["who"] = "" if v == "(nobody)" else v
			_changed()))
	StudioUI.row(g, "Starts at beat", StudioUI.spin(-64, 100000, 1.0 / snap, float(sub.b), func(v: float) -> void:
		sub["b"] = v
		timeline.sort_all()
		_changed()))
	StudioUI.row(g, "Shows for", StudioUI.spin(1.0 / snap, 64, 1.0 / snap, float(sub.len), func(v: float) -> void:
		sub["len"] = v
		_changed(), " beats"))
	_inspector.add_child(StudioUI.hint("The caption takes the speaker's name-plate color in game. Drag the bar's right end on the timeline to resize it."))
	_inspector.add_child(StudioUI.button("Delete subtitle", timeline.delete_selected))
	te.grab_focus.call_deferred()


func _note_form(p: Dictionary, lane: String, n: Dictionary) -> void:
	var is_player := lane == "response"
	_inspector.add_child(StudioUI.header("Player note" if is_player else "Teacher note"))
	var g := StudioUI.grid(_inspector)
	var abs_beat := ChartTimeline.half_start(p, lane) + float(n.b)
	var bpb := int(_proj().get("beats_per_bar", 4))
	StudioUI.row(g, "Position", StudioUI.label("bar %d, beat %.3f" % [floori(abs_beat / bpb) + 1, fposmod(abs_beat, bpb) + 1.0]))
	StudioUI.row(g, "Beat in half", StudioUI.spin(-ChartTimeline.PICKUP if is_player else 0.0, float(p.length) - 1.0 / snap, 1.0 / snap, float(n.b), func(v: float) -> void:
		n["b"] = v
		timeline.sort_all()
		_changed()))
	StudioUI.row(g, "Button", StudioUI.option(Studio.BUTTONS, str(n.btn), func(v: String) -> void:
		n["btn"] = v
		_changed()))
	const POSE := "(button pose)"
	var cur_act := str(n.get("act", ""))
	var act_opt := StudioUI.option([POSE] + Actions.names(), cur_act if not cur_act.is_empty() else POSE, func(v: String) -> void:
		if v == POSE:
			n.erase("act")
		else:
			n["act"] = v
		_changed())
	act_opt.tooltip_text = "A cleaning move (or other named move) the character does on this note, with its tool in hand. Otherwise they strike the button's pose."
	StudioUI.row(g, "Move", act_opt)
	if is_player:
		var clip_row := HBoxContainer.new()
		const TAKE := "(slice of the take)"
		var opt := StudioUI.option([TAKE] + Studio.instance.clip_names(), str(n.get("clip", "")) if not str(n.get("clip", "")).is_empty() else TAKE,
			func(v: String) -> void:
				n["clip"] = "" if v == TAKE else v
				_changed())
		opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		opt.tooltip_text = "Normally a note sings its slice of the player's whole take. Pick a clip to play a separate recording instead."
		clip_row.add_child(opt)
		clip_row.add_child(StudioUI.button("▶", func() -> void: audition(n, lane)))
		StudioUI.row(g, "Vocal", clip_row)
		var len_spin := StudioUI.spin(0, 32, 1.0 / snap, float(n.get("len", 0.0)), func(v: float) -> void:
			if v <= 0.0:
				n.erase("len")
			else:
				n["len"] = v
			_changed())
		len_spin.tooltip_text = "How many beats of the take this note sings. 0 = up to the next player note (or the end of the half)."
		StudioUI.row(g, "Slice length (beats, 0 = auto)", len_spin)
		StudioUI.row(g, "Lyric (optional)", StudioUI.line(str(n.get("text", "")), func(t: String) -> void:
			n["text"] = t
			_changed(), "shown when hit"))
	else:
		StudioUI.row(g, "Speech bubble", StudioUI.line(str(n.get("text", "")), func(t: String) -> void:
			n["text"] = t
			_changed(), "word shown over the teacher"))
	_inspector.add_child(StudioUI.button("Delete note", timeline.delete_selected))


func _phrase_form(p: Dictionary) -> void:
	var solo := ChartTimeline.is_solo(p)
	_inspector.add_child(StudioUI.header("Teacher solo" if solo else "Call & response"))
	var solo_box := CheckBox.new()
	solo_box.text = "Teacher solo (no player half, not scored)"
	solo_box.button_pressed = solo
	solo_box.focus_mode = Control.FOCUS_NONE
	solo_box.toggled.connect(func(on: bool) -> void:
		Studio.instance.snapshot()
		if on:
			p["solo"] = true
			p["response"] = []
		else:
			p.erase("solo")
			if timeline.overlaps(p):
				p["solo"] = true
				Studio.instance.set_status("No room for a player half after this solo (the next block is in the way).", true)
		_changed()
		_build_inspector())
	_inspector.add_child(solo_box)
	var g := StudioUI.grid(_inspector)
	StudioUI.row(g, "Starts at beat", StudioUI.spin(-64, 100000, 1.0 / snap, float(p.start), func(v: float) -> void:
		var old := float(p.start)
		p["start"] = v
		if timeline.overlaps(p):
			p["start"] = old
			Studio.instance.set_status("That would overlap another phrase.", true)
		timeline.sort_all()
		_changed()))
	StudioUI.row(g, "Length" if solo else "Length of each half", StudioUI.spin(0.5, 64, 1.0 / snap, float(p.length), func(v: float) -> void:
		var old := float(p.length)
		p["length"] = v
		if timeline.overlaps(p):
			p["length"] = old
			Studio.instance.set_status("That would overlap the next phrase.", true)
		_changed(), " beats"))
	_inspector.add_child(StudioUI.hint("%d teacher notes · %d player notes" % [p.notes.size(), p.response.size()]))
	var pair_tools := VBoxContainer.new()
	pair_tools.visible = not solo
	_inspector.add_child(pair_tools)
	pair_tools.add_child(StudioUI.button("Copy teacher notes → player", func() -> void:
		Studio.instance.snapshot()
		var old_clips: Array = []
		for n: Dictionary in p.response:
			old_clips.append(n.get("clip", ""))
		var out: Array = []
		for i in p.notes.size():
			var tn: Dictionary = p.notes[i]
			out.append({"b": tn.b, "btn": tn.btn, "text": "", "clip": old_clips[i] if i < old_clips.size() else ""})
		p["response"] = out
		_changed()
		_build_inspector(), "Player answers with the same buttons and timing (keeps clips already assigned, in order)."))
	pair_tools.add_child(StudioUI.button("Clear player notes", func() -> void:
		Studio.instance.snapshot()
		p["response"] = []
		_changed()
		_build_inspector()))
	_inspector.add_child(StudioUI.button("Delete phrase", timeline.delete_selected))


func _summary_form() -> void:
	var phrases: Array = _proj().chart.phrases
	var tn := 0
	var pn := 0
	for p: Dictionary in phrases:
		tn += p.notes.size()
		pn += p.response.size()
	_inspector.add_child(StudioUI.header("Chart"))
	_inspector.add_child(StudioUI.label("%d phrases · %d teacher notes · %d player notes" % [phrases.size(), tn, pn]))
	_inspector.add_child(StudioUI.hint(
		"How to chart a song:\n\n" +
		"1. Song tab: set BPM and \"Beat 1 starts at\", and add the stems, including the player's whole take (no chopping needed).\n\n" +
		"2. Check the bar lines match the waveform here. If they drift, the BPM is off; if they're shifted, adjust \"Beat 1 starts at\".\n\n" +
		"3. Click the Phrases row to add a phrase where the teacher starts a call. Orange = teacher's half, blue = player's half.\n\n" +
		"4. Click in the lanes to place notes only where you want a button press. Or turn on Record taps, press Play and tap along.\n\n" +
		"5. Each player note sings its slice of the take, from the note up to the next one (the blue bar under it). Put each note right where its word starts.\n\n" +
		"6. Play it back with Whole take off and Player notes on to hear a perfect run. Anything that drops out isn't covered by a note."))
