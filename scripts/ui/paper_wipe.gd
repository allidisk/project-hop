class_name PaperWipe
extends CanvasLayer
## Scene transition: a big sheet of paper with a torn, inked leading edge
## slides across, the scene swaps underneath, and the sheet slides away.
## Lives on the Game autoload and keeps running while the tree is paused.

const PAPER := Color("fffaf0")
const INK := Color("2b1d14")
const STRIPE := Color("ffd34f")
const W := 1920.0
const H := 1080.0
const EDGE := 70.0       ## depth of the torn edge
const COVER_TIME := 0.32
const REVEAL_TIME := 0.36

var busy := false
var _sheet: Node2D
var _block: Control


func _ready() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	_block = Control.new()  # swallows clicks mid-wipe
	_block.set_anchors_preset(Control.PRESET_FULL_RECT)
	_block.mouse_filter = Control.MOUSE_FILTER_STOP
	_block.hide()
	add_child(_block)
	_sheet = Node2D.new()
	add_child(_sheet)
	_build_sheet()
	_sheet.hide()


func _build_sheet() -> void:
	# the sheet spans [0, W] with torn edges on both sides, so it can enter
	# from the left and leave to the right
	var pts := PackedVector2Array()
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	var steps := 18
	for i in steps + 1:  # right (leading) edge, top to bottom
		var y := H * i / steps
		pts.append(Vector2(W + (rng.randf_range(0.2, 1.0) if i % 2 else rng.randf_range(0.0, 0.4)) * EDGE, y))
	for i in range(steps, -1, -1):  # left (trailing) edge, bottom to top
		var y := H * i / steps
		pts.append(Vector2(-(rng.randf_range(0.2, 1.0) if i % 2 else rng.randf_range(0.0, 0.4)) * EDGE, y))
	var shadow := Polygon2D.new()
	shadow.polygon = pts
	shadow.color = Color(INK, 0.35)
	shadow.position = Vector2(14, 10)
	_sheet.add_child(shadow)
	var paper := Polygon2D.new()
	paper.polygon = pts
	paper.color = PAPER
	_sheet.add_child(paper)
	# a few pale ruled lines, like notebook paper
	for k in range(1, 12):
		var ln := Line2D.new()
		ln.points = PackedVector2Array([Vector2(0, k * 90.0), Vector2(W, k * 90.0)])
		ln.width = 4.0
		ln.default_color = Color("bcd6ea", 0.55)
		_sheet.add_child(ln)
	var stripe := Line2D.new()
	stripe.points = PackedVector2Array([Vector2(260, 0), Vector2(260, H)])
	stripe.width = 6.0
	stripe.default_color = Color("e88a9a", 0.6)
	_sheet.add_child(stripe)
	var outline := Line2D.new()
	var closed := pts.duplicate()
	closed.append(pts[0])
	outline.points = closed
	outline.width = 8.0
	outline.default_color = INK
	outline.joint_mode = Line2D.LINE_JOINT_ROUND
	_sheet.add_child(outline)
	var logo := Label.new()
	logo.text = Game.TITLE.to_upper()
	logo.add_theme_color_override("font_color", STRIPE)
	logo.add_theme_color_override("font_outline_color", INK)
	logo.add_theme_constant_override("outline_size", 26)
	logo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	logo.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	logo.size = Vector2(W, H)
	logo.rotation_degrees = -4.0
	logo.pivot_offset = Vector2(W, H) * 0.5
	_sheet.add_child(logo)
	logo.add_theme_font_size_override("font_size", PaperUI.fit_size(logo, logo.text, 120, W - 360, 26))


## Wipe to a scene file (or reload the current one when scene is "").
func to_scene(scene: String) -> void:
	if busy:
		return
	busy = true
	_block.show()
	_sheet.show()
	_sheet.position = Vector2(-W - EDGE * 2.0, 0)
	_sheet.rotation_degrees = -2.0
	var t := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	t.tween_property(_sheet, "position:x", 0.0, COVER_TIME).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(_sheet, "rotation_degrees", 0.0, COVER_TIME)
	await t.finished
	get_tree().paused = false
	get_tree().change_scene_to_file(scene)
	# let the new scene build a frame or two under the sheet
	await get_tree().process_frame
	await get_tree().process_frame
	var r := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	r.tween_property(_sheet, "position:x", W + EDGE * 2.0, REVEAL_TIME).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	r.parallel().tween_property(_sheet, "rotation_degrees", 2.5, REVEAL_TIME)
	await r.finished
	_sheet.hide()
	_block.hide()
	busy = false
