class_name Conductor
extends Node
## The song clock. Everything rhythmic reads time from here.
## With a song stream it follows the audio playback position (compensated for
## mix/output latency); without one it runs off the system clock so charts
## can be tested before music exists.

signal beat_hit(beat: int)

var bpm := 100.0
var lead_in_beats := 4.0
var offset_sec := 0.0          ## Time of beat 0 inside the audio file.
var input_latency_sec := 0.0   ## Player calibration: subtracted from press times.
var song_time := 0.0
var playing := false

var _player: AudioStreamPlayer
var _start_usec := 0
var _has_stream := false
var _stream_started := false
var _last_beat := 0


func _ready() -> void:
	_player = AudioStreamPlayer.new()
	_player.bus = "Music"
	add_child(_player)


var _pause_usec := 0


## Pausing the tree pauses the song; shift the system clock too, so the
## clock (used before the music starts) doesn't jump ahead on resume.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		_pause_usec = Time.get_ticks_usec()
	elif what == NOTIFICATION_UNPAUSED and _pause_usec > 0:
		_start_usec += Time.get_ticks_usec() - _pause_usec
		_pause_usec = 0


func sec_per_beat() -> float:
	return 60.0 / bpm


func beat_to_time(beat: float) -> float:
	return beat * sec_per_beat()


func song_beat() -> float:
	return song_time / sec_per_beat()


func start(stream: AudioStream = null) -> void:
	_player.stream = stream
	_has_stream = stream != null
	_stream_started = false
	_start_usec = Time.get_ticks_usec()
	song_time = -lead_in_beats * sec_per_beat()
	_last_beat = floori(-lead_in_beats) - 1
	playing = true


func stop() -> void:
	playing = false
	_player.stop()


## Freshest possible time, used to timestamp button presses between frames.
func now() -> float:
	if not playing:
		return song_time
	var clock := (Time.get_ticks_usec() - _start_usec) / 1000000.0 - lead_in_beats * sec_per_beat()
	if _stream_started and _player.playing:
		clock = _player.get_playback_position() + AudioServer.get_time_since_last_mix() \
			- AudioServer.get_output_latency()
	return clock - offset_sec


func _process(_delta: float) -> void:
	if not playing:
		return
	if _has_stream and not _stream_started and now() >= -offset_sec:
		_player.play()
		_stream_started = true
	song_time = maxf(song_time, now())  # never run backwards on audio position jitter
	var b := floori(song_beat())
	while _last_beat < b:
		_last_beat += 1
		beat_hit.emit(_last_beat)
