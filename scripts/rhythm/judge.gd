class_name Judge
extends Node
## Grades the player's answers and runs the 4-tier mode meter (Terrible, Bad,
## Good, Dope). Hitting the chart well keeps you Good. Accurate play plus
## on-beat freestyle gets you Dope: the teacher steps aside, the whole line
## is yours to freestyle, chart notes become optional, and you stay Dope for as
## long as you keep rapping on the beat.

signal judged(note: Chart.Note, grade: String, delta: float)
signal freestyled(button: String, on_beat: bool)
signal phrase_finished(accuracy: float, old_rank: int, new_rank: int)
signal failed

const WINDOW_PERFECT := 0.045
const WINDOW_GREAT := 0.09
const WINDOW_OK := 0.14
const MISS_AFTER := 0.18
const FREESTYLE_WINDOW := 0.06     ## on-beat freestyle: within this of an 8th note
const FREESTYLE_WINDOW_16 := 0.04  ## ...or within this of a 16th note
const EARLY_WINDOW := 0.11         ## the earliest a press can claim a chart note
const MASH_PENALTY := 0.05         ## accuracy lost per off-beat freestyle press
const MASH_PENALTY_MAX := 0.15     ## ...but never more than this per line
const DOPE_ENTER_FREESTYLES := 2  ## on-beat freestyles over your last two lines (from Good, accuracy 0.9+)
const DOPE_STAY_SCORE := 0.6      ## while Dope: keep your line's rhythm score at least this (0..1)
const PRESS_CAP := 12              ## freestyle presses past this many in one line don't count
const DOPE_GRACE := 1               ## weak lines in a row you can have while Dope before dropping to Good
## Rhythm curve for freestyle (seconds): full marks within RHYTHM_FULL of an
## 8th note, fading to zero over RHYTHM_FADE more; 16ths likewise, worth a bit less.
const GROOVE_MAX := 0.08           ## the most a groove offset can shift freestyle judging (s)
const RHYTHM_FULL := 0.03
const RHYTHM_FADE := 0.07
const RHYTHM16_FULL := 0.012
const RHYTHM16_FADE := 0.03
const RHYTHM16_WEIGHT := 0.0         ## 16ths off: they let random mashing score too well

const GRADE_VALUE := {"perfect": 1.0, "great": 0.8, "ok": 0.5, "sloppy": 0.25, "wrong": 0.1, "miss": 0.0}
const GRADE_POINTS := {"perfect": 300, "great": 200, "ok": 100, "sloppy": 40, "wrong": 10, "miss": 0}
const GRADE_COLORS := {
	"perfect": Color("ff4f9a"), "great": Color("4fb06a"), "ok": Color("3fc1c9"),
	"sloppy": Color("e0a030"), "wrong": Color("9a6b4f"), "miss": Color("6b5b95"),
}

enum Rank { TERRIBLE, BAD, GOOD, DOPE }
const RANK_NAMES := ["TERRIBLE", "BAD", "GOOD", "DOPE"]  ## shown on the HUD; DOPE needs freestyle
const RANK_COLORS := [Color("6b5b95"), Color("e0a030"), Color("4fb06a"), Color("ff4f9a")]

var chart: Chart
var conductor: Conductor
var active := false
var rank: int = Rank.GOOD
var score := 0
var combo := 0
var max_combo := 0
var counts := {}

var _idx := 0
var _points := 0.0
var _freestyle_good := 0
var _freestyle_bad := 0
var _terrible_streak := 0
var _prev_freestyle_good := 0
var _presses := 0        ## presses this line (for the press cap)
var _dope_points := 0.0  ## while Dope: rhythm points this line
var _dope_presses := 0
var _dope_slips := 0
## While Dope: the last line was weak (one more and you drop to Good).
var dope_warning := false


func is_dope() -> bool:
	return rank == Rank.DOPE


func begin(c: Chart, cond: Conductor) -> void:
	chart = c
	conductor = cond
	active = true
	_idx = 0
	for g: String in GRADE_VALUE:
		counts[g] = 0
	_reset_phrase()


func current_phrase() -> Chart.Phrase:
	if chart == null or _idx >= chart.phrases.size():
		return null
	return chart.phrases[_idx]


func _process(_delta: float) -> void:
	if not active:
		return
	var p := current_phrase()
	if p == null:
		return
	var t := conductor.song_time
	if p.solo:  # teacher-only bar: nothing to judge, no rank change
		if t > conductor.beat_to_time(p.end_beat):
			_idx += 1
			_reset_phrase()
		return
	for n: Chart.Note in p.player:
		if not n.judged and t > conductor.beat_to_time(n.beat) + MISS_AFTER:
			if is_dope():  # chart notes are optional while Dope
				n.judged = true
				n.grade = "skip"
				play_log.append({"type": "skipped (Dope)", "note_beat": n.beat, "note_btn": n.button, "line": _idx})
				continue
			play_log.append({"type": "miss", "note_beat": n.beat, "note_btn": n.button, "line": _idx})
			_grade(n, "miss", MISS_AFTER)
	if t > conductor.beat_to_time(p.end_beat) + MISS_AFTER:
		_finish_phrase(p)


## Every press and line result of this play, for reviewing a run afterwards
## (the stage saves it to user://logs/).
var play_log: Array = []


func _log_press(btn: String, t: float, result: String, extra := {}) -> void:
	var e := {"type": "press", "btn": btn, "song_time": snappedf(t, 0.0001),
		"beat": snappedf(t / conductor.sec_per_beat(), 0.001), "line": _idx, "result": result}
	e.merge(extra)
	play_log.append(e)


func on_button(btn: String) -> void:
	var p := current_phrase()
	if not active or p == null:
		return
	var t := conductor.now() - conductor.input_latency_sec
	var beat := t / conductor.sec_per_beat()
	if p.solo:
		_log_press(btn, t, "ignored", {"why": "teacher solo"})
		return
	# Presses during the teacher's turn (or after the response) are free,
	# except while Dope: then the teacher's half is yours to freestyle too.
	var in_teacher_half := t < conductor.beat_to_time(p.player_start()) - MISS_AFTER
	if in_teacher_half and not is_dope():
		_log_press(btn, t, "ignored", {"why": "teacher's turn (freestyle only counts in your half)"})
		return
	if beat > p.end_beat:
		_log_press(btn, t, "ignored", {"why": "after your half ended"})
		return

	_presses += 1
	# A press may claim a note only if it's not too early: anything earlier
	# than EARLY_WINDOW (and never as early as a 16th before it) is a
	# freestyle, so riffing between dense notes can't steal the next one.
	var early := minf(EARLY_WINDOW, conductor.sec_per_beat() * 0.25 * 0.8)
	var best: Chart.Note = null
	var best_d := INF
	for n: Chart.Note in p.player:
		if n.judged or in_teacher_half:
			continue
		var d := t - conductor.beat_to_time(n.beat)
		if d >= -early and d <= MISS_AFTER and absf(d) < absf(best_d):
			best = n
			best_d = d

	# A different button only counts as a wrong hit when it lands right on the
	# note; further off it's a freestyle and the note is still there to hit.
	# While Dope, buttons never matter: only a press with the note's own button
	# takes the note; anything else is just a freestyle scored on rhythm.
	var claims := best != null and (best.button == btn or (absf(best_d) <= WINDOW_GREAT and not is_dope()))
	if claims:
		var ad := absf(best_d)
		var grade := "sloppy"
		if best.button != btn:
			grade = "wrong"
		elif ad <= WINDOW_PERFECT:
			grade = "perfect"
		elif ad <= WINDOW_GREAT:
			grade = "great"
		elif ad <= WINDOW_OK:
			grade = "ok"
		_log_press(btn, t, "note", {"note_beat": best.beat, "note_btn": best.button, "grade": grade,
			"off_ms": roundi(best_d * 1000.0)})
		if best.button == btn:
			_note_offset(best_d)
		_grade(best, grade, best_d)
		return

	# Not on a chart note: freestyle, scored purely on rhythm. Past the
	# per-line press cap it scores nothing, so mashing can't buy Dope.
	var spb := conductor.sec_per_beat()
	# measured against the player's own groove (how early/late they've been
	# landing chart notes this song), so a consistent feel isn't punished
	var gb := (t - groove_bias()) / spb
	var off8 := absf(gb * 2.0 - roundf(gb * 2.0)) * spb * 0.5
	var off16 := absf(gb * 4.0 - roundf(gb * 4.0)) * spb * 0.25
	var over_cap := _presses > PRESS_CAP
	if over_cap:  # past the cap a press simply doesn't count, so mashing gains nothing
		_log_press(btn, t, "ignored", {"why": "over the %d-press cap for this line" % PRESS_CAP})
		return
	var rs := rhythm_score(off8, off16)
	var on_beat := rs >= 0.5
	_log_press(btn, t, "freestyle", {"on_beat": on_beat, "rhythm_score": snappedf(rs, 0.01), "groove_ms": roundi(groove_bias() * 1000.0),
		"off_8th_ms": roundi(off8 * 1000.0), "off_16th_ms": roundi(off16 * 1000.0),
		"press_in_line": _presses, "over_press_cap": over_cap,
		"near_note": "%s on %s, %+d ms" % [best.button, best.beat, roundi(best_d * 1000.0)] if best else ""})
	if is_dope():
		_dope_points += rs
		_dope_presses += 1
	if on_beat:
		_freestyle_good += 1
		score += roundi((100 if rank == Rank.DOPE else 50) * rs)
	else:
		_freestyle_bad += 1
	freestyled.emit(btn, on_beat)


var _recent_note_offsets: Array[float] = []


## The player's groove: median of how early (-) / late (+) their recent chart
## note hits landed, in seconds (clamped), used to judge freestyle rhythm.
func groove_bias() -> float:
	if _recent_note_offsets.size() < 4:
		return 0.0
	var s := _recent_note_offsets.duplicate()
	s.sort()
	return clampf(s[s.size() / 2], -GROOVE_MAX, GROOVE_MAX)


func _note_offset(d: float) -> void:
	_recent_note_offsets.append(d)
	if _recent_note_offsets.size() > 16:
		_recent_note_offsets.pop_front()


## How on-the-beat a freestyle press is, 0..1, on a smooth curve: full marks
## near an 8th note, fading out further off (a tight 16th counts a bit less).
static func rhythm_score(off8: float, off16: float) -> float:
	var s8 := clampf(1.0 - (off8 - RHYTHM_FULL) / RHYTHM_FADE, 0.0, 1.0)
	var s16 := clampf(1.0 - (off16 - RHYTHM16_FULL) / RHYTHM16_FADE, 0.0, 1.0) * RHYTHM16_WEIGHT
	return maxf(s8, s16)


func _grade(n: Chart.Note, grade: String, delta: float) -> void:
	n.judged = true
	n.grade = grade
	counts[grade] += 1
	_points += GRADE_VALUE[grade]
	if grade in ["perfect", "great", "ok"]:
		combo += 1
		max_combo = maxi(max_combo, combo)
	else:
		combo = 0
	score += GRADE_POINTS[grade] * (2 if rank == Rank.DOPE else 1)
	if is_dope():  # while Dope, a chart note is just another beat you rapped on
		_dope_points += GRADE_VALUE[grade]
		_dope_presses += 1
	judged.emit(n, grade, delta)


func _finish_phrase(p: Chart.Phrase) -> void:
	var acc := 1.0 if p.player.is_empty() else _points / p.player.size()
	acc = clampf(acc - minf(MASH_PENALTY * _freestyle_bad, MASH_PENALTY_MAX), 0.0, 1.0)  # mashing costs you (a bit)
	var old := rank
	var recent_freestyle := _freestyle_good + _prev_freestyle_good
	match rank:
		Rank.DOPE:
			# Dope is about the flow, not the chart: keep rapping, on the beat.
			acc = _dope_points / maxf(1.0, _dope_presses)
			if _dope_presses == 0 or acc < DOPE_STAY_SCORE:
				_dope_slips += 1
				if _dope_slips > DOPE_GRACE:
					rank = Rank.GOOD
			else:
				_dope_slips = 0
			dope_warning = rank == Rank.DOPE and _dope_slips > 0
		Rank.GOOD:
			if acc >= 0.9 and recent_freestyle >= DOPE_ENTER_FREESTYLES:
				rank = Rank.DOPE
				_dope_slips = 0
				dope_warning = false
			elif acc < 0.5:
				rank = Rank.BAD
		Rank.BAD:
			if acc >= 0.8:
				rank = Rank.GOOD
			elif acc < 0.5:
				rank = Rank.TERRIBLE
		Rank.TERRIBLE:
			if acc >= 0.8:
				rank = Rank.BAD
	play_log.append({"type": "line", "line": _idx, "your_half": [p.player_start(), p.end_beat],
		"notes": p.player.size(), "note_points": snappedf(_points, 0.01),
		"freestyle_on_beat": _freestyle_good, "freestyle_off_beat": _freestyle_bad,
		"accuracy": snappedf(acc, 0.001), "mode_before": RANK_NAMES[old], "mode_after": RANK_NAMES[rank],
		"freestyle_last_two_lines": recent_freestyle, "presses": _presses, "dope_warning": dope_warning, "dope_rule": _dope_rule(old)})
	_prev_freestyle_good = _freestyle_good if old != Rank.DOPE else 0
	_terrible_streak = _terrible_streak + 1 if rank == Rank.TERRIBLE else 0
	_idx += 1
	_reset_phrase()
	phrase_finished.emit(acc, old, rank)
	if _terrible_streak >= 2:
		active = false
		failed.emit()


func _reset_phrase() -> void:
	_points = 0.0
	_freestyle_good = 0
	_freestyle_bad = 0
	_presses = 0
	_dope_points = 0.0
	_dope_presses = 0


## Plain-language Dope rule for a line, given the mode it started in (for the play log).
static func _dope_rule(from_rank: int) -> String:
	match from_rank:
		Rank.DOPE:
			return "to STAY Dope: keep pressing on the beat (any button, either half); line rhythm score %.2f+ (one weak line is a warning, two in a row drops you); chart notes optional; freestyle presses past %d in a line don't count" % [DOPE_STAY_SCORE, PRESS_CAP]
		Rank.GOOD:
			return "to REACH Dope: accuracy 0.9+ on this line, and %d+ on-beat freestyles across this line and the one before" % DOPE_ENTER_FREESTYLES
		_:
			return "Dope is only reachable from Good (accuracy 0.8+ moves you up one mode)"
