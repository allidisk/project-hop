extends Control
## The studio splashes every launch opens with: Flintdisk Games (white art, on
## black), then "Presented by... G-Block Games" (black art, on white). Each
## fades in, holds, and fades out; A / Enter / Start / click skips ahead.
## Then on to the demo notice (which goes straight to the title outside the demo).

const SPLASHES := [
	{"tex": "res://assets/sprites/ui/splash/splash_icon.png", "bg": Color.BLACK},
	{"tex": "res://assets/sprites/ui/splash/splash_gblock.png", "bg": Color.WHITE},
]
const FADE := 0.5
const HOLD := 2.2

var _bg: ColorRect
var _art: TextureRect
var _skip := false
var _started := 0.0


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	Game.show_watermark(false)
	_bg = ColorRect.new()
	_bg.color = Color.BLACK
	_bg.size = Vector2(1920, 1080)
	add_child(_bg)
	_art = TextureRect.new()
	_art.stretch_mode = TextureRect.STRETCH_KEEP
	add_child(_art)
	_run()


func _run() -> void:
	for s: Dictionary in SPLASHES:
		var tex := load(s.tex) as Texture2D
		if tex == null:
			continue
		_art.texture = tex
		_art.size = tex.get_size()
		# Centre the drawn part, not the canvas (the art isn't centred on it).
		var used := tex.get_image().get_used_rect()
		_art.position = Vector2(960, 540) - Vector2(used.position) - Vector2(used.size) * 0.5
		_art.modulate.a = 0.0
		await _tween_bg(s.bg)
		_skip = false
		_started = Time.get_ticks_msec() / 1000.0
		await _fade_art(1.0)
		var t := 0.0
		while t < HOLD and not _skip:
			await get_tree().process_frame
			t += get_process_delta_time()
		await _fade_art(0.0)
	await _tween_bg(Color.BLACK)
	Game.show_watermark(true)
	Game.goto(Game.DEMO_NOTICE_SCENE)


func _fade_art(to: float) -> void:
	var tw := create_tween()
	tw.tween_property(_art, "modulate:a", to, FADE * (0.5 if _skip else 1.0))
	await tw.finished


func _tween_bg(c: Color) -> void:
	if _bg.color == c:
		return
	var tw := create_tween()
	tw.tween_property(_bg, "color", c, 0.25)
	await tw.finished


func _input(e: InputEvent) -> void:
	if Time.get_ticks_msec() / 1000.0 - _started < 0.3:
		return
	var pressed: bool = e.is_action_pressed("ui_accept") \
		or (e is InputEventJoypadButton and e.pressed and (e as InputEventJoypadButton).button_index == JOY_BUTTON_START) \
		or (e is InputEventMouseButton and e.pressed and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT)
	if pressed:
		_skip = true
		get_viewport().set_input_as_handled()
