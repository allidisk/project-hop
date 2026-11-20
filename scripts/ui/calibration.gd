extends Control
## Timing calibration: menubeat.ogg loops (110 BPM) and the player taps along.
## The median of how early/late they tap becomes Game.input_offset_ms, which
## every song applies to press times so hits line up with the music.
##
## Controls (any game button taps during the test):
##   idle / result: Down/A = start test, Left/X = -5 ms, Right/B = +5 ms,
##                  Up/Y = reset to 0, Esc/Back = save and go back.

const BEAT_FILE := "res://assets/mus/menubeat.ogg"
const BPM := 110.0
const FIRST_BEAT := 0.0191      ## where beat 1 lands in menubeat.ogg (s)
const COUNT_IN := 4             ## beats to listen before taps count
const TAPS := 16                ## taps to measure
const MAX_OFF := 0.2            ## taps further than this from a beat are ignored (s)
const RANGE_MS := 150.0         ## the scale shows +-this many ms

enum Mode { IDLE, RUNNING, DONE }

var mode := Mode.IDLE
var taps: Array[float] = []     ## ms, - = early
var _player: AudioStreamPlayer
var _len := 0.0
var _loops := 0
var _last_pos := 0.0
var _start_beat := 0.0
var _title: Label
var _info: Label
var _status: Label
var _scale: Control
var _pulse := 0.0


func _spb() -> float:
	return 60.0 / BPM


## Seconds since the loop started playing, as heard (latency compensated).
func _clock() -> float:
	if not _player.playing:
		return 0.0
	var pos := _player.get_playback_position()
	if pos < _last_pos - 1.0:
		_loops += 1
	_last_pos = pos
	return _loops * _len + pos + AudioServer.get_time_since_last_mix() - AudioServer.get_output_latency()


func _beat_at(t: float) -> float:
	return (t - FIRST_BEAT) / _spb()


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color("9fd3e0")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.offset_left = 160
	box.offset_right = -160
	box.offset_top = 80
	box.add_theme_constant_override("separation", 28)
	add_child(box)
	_title = _label(box, "TIMING CALIBRATION", 80)
	_info = _label(box, "", 34)
	_scale = Control.new()
	_scale.custom_minimum_size = Vector2(0, 260)
	_scale.draw.connect(_draw_scale)
	box.add_child(_scale)
	_status = _label(box, "", 40)

	var s: AudioStream = load(BEAT_FILE)
	if s is AudioStreamOggVorbis:
		s = s.duplicate()
		(s as AudioStreamOggVorbis).loop = true
	_len = s.get_length()
	_player = AudioStreamPlayer.new()
	_player.bus = "Music"
	_player.stream = s
	add_child(_player)
	_player.play()
	_refresh()


func _label(parent: Control, text: String, font_size: int) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", Color.WHITE)
	l.add_theme_color_override("font_outline_color", ButtonGlyph.INK)
	l.add_theme_constant_override("outline_size", maxi(8, font_size / 5))
	parent.add_child(l)
	return l


func _offset_text(ms: float) -> String:
	if absf(ms) < 0.5:
		return "0 ms (right on the beat)"
	return "%+d ms (you tap %d ms %s)" % [roundi(ms), absi(roundi(ms)), "early" if ms < 0 else "late"]


func _refresh() -> void:
	match mode:
		Mode.IDLE:
			_info.text = "Tap any button along with the beat, %d times. Listen to the kick and snare rather than watching the screen.\n\nCurrent offset: %s" % [TAPS, _offset_text(Game.input_offset_ms)]
			_status.text = "A / Enter  start the test      ◀ ▶  −5 / +5 ms      Y / W  reset to 0      B / Esc  save & exit"
		Mode.RUNNING:
			var n := taps.size()
			_info.text = "Listen..." if _beat_at(_clock()) < _start_beat + COUNT_IN else "Tap along!  %d / %d" % [n, TAPS]
			_status.text = ""
		Mode.DONE:
			_info.text = "Done! New offset: %s\nIt's saved, and every song uses it." % _offset_text(Game.input_offset_ms)
			_status.text = "A / Enter  test again      ◀ ▶  −5 / +5 ms      Y / W  reset to 0      B / Esc  exit"
	_scale.queue_redraw()


func _process(delta: float) -> void:
	var b := _beat_at(_clock())
	_pulse = pow(1.0 - fposmod(b, 1.0), 4.0)
	if mode == Mode.RUNNING:
		_refresh()
	else:
		_scale.queue_redraw()
	_title.scale = Vector2.ONE * (1.0 + 0.03 * _pulse)
	_title.pivot_offset = _title.size * 0.5


func _unhandled_input(event: InputEvent) -> void:
	if event.is_echo() or not event.is_pressed():
		return
	if event.is_action_pressed("skip"):
		Game.save_settings()
		Game.goto(Game.OPTIONS_SCENE)
		return
	if mode == Mode.RUNNING:
		for btn in InputSetup.BUTTONS:
			if event.is_action_pressed("btn_" + btn):
				_tap()
				return
		if event.is_action_pressed("start"):
			_tap()
		return
	# menu controls (B / Esc back, A start, D-pad or arrows to nudge, Y reset)
	if event.is_action_pressed("ui_cancel"):
		Game.save_settings()
		Game.goto(Game.OPTIONS_SCENE)
	elif event.is_action_pressed("ui_accept") or event.is_action_pressed("btn_south"):
		_begin()
	elif event.is_action_pressed("ui_left"):
		_nudge(-5.0)
	elif event.is_action_pressed("ui_right"):
		_nudge(5.0)
	elif event.is_action_pressed("btn_north"):
		Game.input_offset_ms = 0.0
		Game.save_settings()
		_refresh()


func _begin() -> void:
	taps.clear()
	mode = Mode.RUNNING
	_start_beat = ceilf(_beat_at(_clock()))
	_refresh()


func _nudge(ms: float) -> void:
	Game.input_offset_ms += ms
	Game.save_settings()
	_refresh()


func _tap() -> void:
	var t := _clock()
	var b := _beat_at(t)
	if b < _start_beat + COUNT_IN - 0.5:
		return  # still listening
	var off := (b - roundf(b)) * _spb()
	if absf(off) > MAX_OFF:
		return
	taps.append(off * 1000.0)
	if taps.size() >= TAPS:
		_finish()
	else:
		_refresh()


func _finish() -> void:
	var sorted := taps.duplicate()
	sorted.sort()
	var median: float = sorted[sorted.size() / 2]
	Game.input_offset_ms = roundf(median)
	Game.save_settings()
	mode = Mode.DONE
	_refresh()


## The scale: a centre line for "on the beat", every tap as a dot, the
## median/current offset as a marker, and a beat pulse.
func _draw_scale() -> void:
	var w := _scale.size.x
	var h := _scale.size.y
	var cy := h * 0.5
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1.0, 0.98, 0.92, 0.94)
	sb.border_color = ButtonGlyph.INK
	sb.set_border_width_all(5)
	sb.set_corner_radius_all(26)
	_scale.draw_style_box(sb, Rect2(Vector2.ZERO, Vector2(w, h)))
	var font := ThemeDB.fallback_font
	var to_x := func(ms: float) -> float: return w * 0.5 + clampf(ms / RANGE_MS, -1.0, 1.0) * (w * 0.5 - 60.0)
	for ms in [-150, -100, -50, 0, 50, 100, 150]:
		var x: float = to_x.call(float(ms))
		_scale.draw_line(Vector2(x, cy - (60 if ms == 0 else 30)), Vector2(x, cy + (60 if ms == 0 else 30)),
			Color(ButtonGlyph.INK, 0.8 if ms == 0 else 0.3), 4.0 if ms == 0 else 2.0)
		_scale.draw_string(font, Vector2(x - 50, h - 22), ("on beat" if ms == 0 else "%+d" % ms), HORIZONTAL_ALIGNMENT_CENTER, 100, 22, ButtonGlyph.INK)
	_scale.draw_string(font, Vector2(24, 40), "EARLY", HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color("e86f4f"))
	_scale.draw_string(font, Vector2(w - 110, 40), "LATE", HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color("4fa3e8"))
	# beat pulse at the centre
	_scale.draw_circle(Vector2(w * 0.5, cy), 18.0 + 22.0 * _pulse, Color(Judge.RANK_COLORS[Judge.Rank.DOPE], 0.25 + 0.5 * _pulse))
	for i in taps.size():
		var x: float = to_x.call(taps[i])
		_scale.draw_circle(Vector2(x, cy + (i % 3 - 1) * 14.0), 10.0, Color(ButtonGlyph.INK, 0.75))
	# current offset marker
	var ox: float = to_x.call(Game.input_offset_ms)
	_scale.draw_colored_polygon(PackedVector2Array([Vector2(ox, cy - 70), Vector2(ox - 16, cy - 98), Vector2(ox + 16, cy - 98)]),
		Judge.RANK_COLORS[Judge.Rank.GOOD])
	_scale.draw_string(font, Vector2(ox - 80, cy - 104), "your offset", HORIZONTAL_ALIGNMENT_CENTER, 160, 22, ButtonGlyph.INK)
