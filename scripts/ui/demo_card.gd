class_name DemoCard
extends Control
## A full-screen paper card for the demo's notices: the disclaimer at launch
## and the thank-you after the song. Fill in `heading`, `lines` and `next`
## before adding it to the tree. A / Enter / Start / click continues (after a
## short beat, so a held button from the last screen doesn't skip it).

var heading := ""
var lines: Array = []  # [text, size, color] rows; color is optional
var footer := "A / Enter  continue"
var next := Game.MENU_SCENE
var _ready_at := 0.0
var _done := false


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	Game.play_menu_music()
	PaperUI.background(self)
	var title := PaperUI.title(heading, 104)
	title.size = Vector2(1920, 170)
	title.position = Vector2(0, 60)
	add_child(title)
	var card := PaperUI.card(PaperUI.PAPER, 8, 28, Vector4(70, 40, 70, 44))
	add_child(card)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 22)
	card.add_child(box)
	for row: Array in lines:
		var l := PaperUI.label(str(row[0]), int(row[1]), row[2] if row.size() > 2 else PaperUI.INK, HORIZONTAL_ALIGNMENT_CENTER)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(1300, 0)
		box.add_child(l)
	card.reset_size()
	card.size = card.get_combined_minimum_size()
	card.position = Vector2((1920 - card.size.x) * 0.5, maxf(250.0, (1080 - card.size.y) * 0.5 + 40))
	var help := PaperUI.on_bg(footer, 30)
	help.size = Vector2(1920, 44)
	help.position = Vector2(0, 990)
	add_child(help)
	help.modulate.a = 0.0
	create_tween().tween_property(help, "modulate:a", 1.0, 0.4).set_delay(0.8)
	_ready_at = Time.get_ticks_msec() / 1000.0 + 0.8


func _continue() -> void:
	if _done or Time.get_ticks_msec() / 1000.0 < _ready_at:
		return
	_done = true
	Game.goto(next)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_echo() or not event.is_pressed():
		return
	if event.is_action_pressed("ui_accept") or (event is InputEventJoypadButton and (event as InputEventJoypadButton).button_index == JOY_BUTTON_START) \
			or (event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT):
		_continue()
