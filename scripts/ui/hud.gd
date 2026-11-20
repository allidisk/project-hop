class_name Hud
extends CanvasLayer
## Score, rank meter, grade popups, title/results text and the prompt bar.
## Laid out for the 1920x1080 base resolution (stretch mode scales it).

var score_label: Label
var rank_label: Label
var combo_label: Label
var center_label: Label
var feedback_label: Label
var help_label: Label
var bar: PromptBar

var subtitle_label: Label

var _fb_tween: Tween
var _center_tween: Tween
var _sub_box: Panel
var _card: PanelContainer
var _card_label: Label
var _card_tween: Tween
var _sub_text := ""


## Show a caption (empty text hides it).
func set_subtitle(text: String, col := Color.WHITE) -> void:
	if text == _sub_text:
		return
	_sub_text = text
	_sub_box.visible = not text.is_empty()
	subtitle_label.text = text
	subtitle_label.add_theme_color_override("font_color", col)
	if not text.is_empty():
		_sub_box.modulate.a = 0.0
		create_tween().tween_property(_sub_box, "modulate:a", 1.0, 0.08)


## Pop a step title card in, hold it, and toss it away.
func show_section(title: String) -> void:
	if title.is_empty():
		return
	_card_label.text = title
	_card.visible = true
	_card.reset_size()
	var sz := _card.get_combined_minimum_size()
	_card.size = sz
	_card.pivot_offset = sz * 0.5
	var home := Vector2(960.0 - sz.x * 0.5, 170.0)
	_card.position = home + Vector2(0, -260)
	_card.rotation_degrees = -14.0
	_card.scale = Vector2(0.6, 0.6)
	_card.modulate.a = 1.0
	if _card_tween:
		_card_tween.kill()
	_card_tween = create_tween()
	_card_tween.set_parallel(true)
	_card_tween.tween_property(_card, "position", home, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_card_tween.tween_property(_card, "rotation_degrees", -3.0, 0.5).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	_card_tween.tween_property(_card, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_card_tween.chain().tween_interval(1.6)
	_card_tween.chain().tween_property(_card, "position", home + Vector2(900, -120), 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	_card_tween.tween_property(_card, "rotation_degrees", 25.0, 0.35)
	_card_tween.chain().tween_callback(_card.hide)


func _ready() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	score_label = _label(root, 44, Rect2(40, 24, 700, 70))
	combo_label = _label(root, 32, Rect2(40, 92, 700, 50))
	rank_label = _label(root, 64, Rect2(1180, 20, 700, 90), HORIZONTAL_ALIGNMENT_RIGHT)
	feedback_label = _label(root, 80, Rect2(0, 600, 1920, 110), HORIZONTAL_ALIGNMENT_CENTER)
	center_label = _label(root, 96, Rect2(0, 250, 1920, 400), HORIZONTAL_ALIGNMENT_CENTER)
	help_label = _label(root, 26, Rect2(0, 1030, 1920, 40), HORIZONTAL_ALIGNMENT_CENTER)
	help_label.text = "Face buttons  /  WASD or Arrows      Shoulders  /  Q E"

	bar = PromptBar.new()
	bar.position = Vector2(240, 850)
	bar.size = Vector2(1440, 160)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bar)
	bar.visible = false

	# Subtitles: a dark caption strip just above the button bar.
	_sub_box = Panel.new()
	_sub_box.position = Vector2(240, 742)
	_sub_box.size = Vector2(1440, 96)
	_sub_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.1, 0.07, 0.05, 0.62)
	sb.set_corner_radius_all(22)
	_sub_box.add_theme_stylebox_override("panel", sb)
	root.add_child(_sub_box)
	subtitle_label = _label(_sub_box, 46, Rect2(20, 0, 1400, 96), HORIZONTAL_ALIGNMENT_CENTER)
	subtitle_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_sub_box.visible = false

	# Step title card ("Step 1"), a paper card that pops in.
	_card = PanelContainer.new()
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var cs := StyleBoxFlat.new()
	cs.bg_color = Color("fffaf0")
	cs.border_color = ButtonGlyph.INK
	cs.set_border_width_all(8)
	cs.set_corner_radius_all(26)
	cs.shadow_color = Color(ButtonGlyph.INK, 0.4)
	cs.shadow_offset = Vector2(10, 12)
	cs.content_margin_left = 60
	cs.content_margin_right = 60
	cs.content_margin_top = 10
	cs.content_margin_bottom = 14
	_card.add_theme_stylebox_override("panel", cs)
	_card_label = Label.new()
	_card_label.add_theme_font_size_override("font_size", 110)
	_card_label.add_theme_color_override("font_color", ButtonGlyph.INK)
	_card.add_child(_card_label)
	root.add_child(_card)
	_card.visible = false


func _label(parent: Control, font_size: int, rect: Rect2, align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.position = rect.position
	l.size = rect.size
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", Color.WHITE)
	l.add_theme_color_override("font_outline_color", ButtonGlyph.INK)
	l.add_theme_constant_override("outline_size", maxi(8, font_size / 5))
	parent.add_child(l)
	return l


func show_title(title: String) -> void:
	center_label.modulate = Color.WHITE
	center_label.text = "%s\n\n[ press any button ]" % title


func start_play() -> void:
	center_label.text = ""
	bar.visible = true


func update_play(beat: float, phrase: Chart.Phrase, judge: Judge) -> void:
	bar.beat = beat
	bar.phrase = phrase
	bar.queue_redraw()
	score_label.text = "SCORE  %d" % judge.score
	combo_label.text = "COMBO  %d" % judge.combo if judge.combo >= 2 else ""
	rank_label.text = Judge.RANK_NAMES[judge.rank]
	rank_label.add_theme_color_override("font_color", Judge.RANK_COLORS[judge.rank])


func popup(text: String, col: Color) -> void:
	feedback_label.text = text
	feedback_label.add_theme_color_override("font_color", col)
	feedback_label.modulate.a = 1.0
	feedback_label.position.y = 590
	if _fb_tween:
		_fb_tween.kill()
	_fb_tween = create_tween().set_parallel(true)
	_fb_tween.tween_property(feedback_label, "position:y", 560.0, 0.12).set_ease(Tween.EASE_OUT)
	_fb_tween.tween_property(feedback_label, "modulate:a", 0.0, 0.3).set_delay(0.35)


func flash_center(text: String, col := Color.WHITE) -> void:
	center_label.text = text
	center_label.add_theme_color_override("font_color", col)
	center_label.modulate.a = 1.0
	if _center_tween:
		_center_tween.kill()
	_center_tween = create_tween()
	_center_tween.tween_property(center_label, "modulate:a", 0.0, 0.5).set_delay(0.25)


## The results card: a paper card that swings in with the mode stamped on it,
## the score counting up, the hit breakdown and best combo.
func show_results(judge: Judge, failed: bool) -> void:
	bar.visible = false
	set_subtitle("")
	if _center_tween:
		_center_tween.kill()
	center_label.text = ""
	feedback_label.text = ""
	score_label.text = ""
	combo_label.text = ""
	rank_label.text = ""
	help_label.text = ""

	var card := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("fffaf0")
	sb.border_color = ButtonGlyph.INK
	sb.set_border_width_all(9)
	sb.set_corner_radius_all(30)
	sb.shadow_color = Color(ButtonGlyph.INK, 0.45)
	sb.shadow_offset = Vector2(12, 14)
	sb.content_margin_left = 70
	sb.content_margin_right = 70
	sb.content_margin_top = 30
	sb.content_margin_bottom = 36
	card.add_theme_stylebox_override("panel", sb)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	card.add_child(box)
	var col: Color = Judge.RANK_COLORS[judge.rank]
	box.add_child(_results_label("TRY AGAIN..." if failed else "SONG CLEAR!", 88, ButtonGlyph.INK))
	var score_l := _results_label("SCORE  0", 60, ButtonGlyph.INK)
	box.add_child(score_l)
	var c := judge.counts
	var grades := HBoxContainer.new()
	grades.alignment = BoxContainer.ALIGNMENT_CENTER
	grades.add_theme_constant_override("separation", 34)
	for g in ["perfect", "great", "ok", "sloppy", "miss"]:
		var gl := _results_label("%s\n%d" % [g.to_upper(), int(c.get(g, 0))], 34, Judge.GRADE_COLORS[g])
		gl.add_theme_color_override("font_outline_color", ButtonGlyph.INK)
		gl.add_theme_constant_override("outline_size", 8)
		grades.add_child(gl)
	box.add_child(grades)
	box.add_child(_results_label("BEST COMBO  %d" % judge.max_combo, 40, ButtonGlyph.INK))
	var prompt := _results_label("[ press any button ]", 30, Color(ButtonGlyph.INK, 0.6))
	box.add_child(prompt)
	add_child(card)
	card.reset_size()
	var sz := card.get_combined_minimum_size()
	card.size = sz
	card.pivot_offset = sz * 0.5
	var home := Vector2(700 - sz.x * 0.5, 540 - sz.y * 0.5 - 40)  # left of centre: Hop celebrates on the right
	card.position = home + Vector2(0, -900)
	card.rotation_degrees = -12.0

	# the mode, stamped at an angle over the card's corner
	var stamp := Label.new()
	stamp.text = Judge.RANK_NAMES[judge.rank]
	stamp.add_theme_font_size_override("font_size", 110)
	stamp.add_theme_color_override("font_color", col)
	stamp.add_theme_color_override("font_outline_color", ButtonGlyph.INK)
	stamp.add_theme_constant_override("outline_size", 22)
	stamp.reset_size()
	stamp.pivot_offset = stamp.size * 0.5
	stamp.position = home + Vector2(sz.x - stamp.size.x * 0.55, -stamp.size.y * 0.45)
	stamp.rotation_degrees = 14.0
	stamp.scale = Vector2.ONE * 3.0
	stamp.modulate.a = 0.0
	add_child(stamp)

	var t := create_tween()
	t.tween_property(card, "position", home, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(card, "rotation_degrees", -2.0, 0.6).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	t.tween_method(func(v: float) -> void: score_l.text = "SCORE  %d" % roundi(v), 0.0, float(judge.score), 0.9) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.tween_property(stamp, "modulate:a", 1.0, 0.05)
	t.parallel().tween_property(stamp, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_callback(func() -> void:
		var pt := create_tween().set_loops()
		pt.tween_property(prompt, "modulate:a", 0.3, 0.5)
		pt.tween_property(prompt, "modulate:a", 1.0, 0.5))


func _results_label(text: String, size: int, col: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	return l


var _tip_queue: Array = []
var _tip_showing := false


## A one-off tip on a paper note near the top of the screen (queued, so two
## tips never overlap).
func show_tip(text: String, secs := 5.0) -> void:
	_tip_queue.append([text, secs])
	if not _tip_showing:
		_next_tip()


func _next_tip() -> void:
	if _tip_queue.is_empty():
		_tip_showing = false
		return
	_tip_showing = true
	var item: Array = _tip_queue.pop_front()
	var text: String = item[0]
	var secs: float = item[1]
	var card := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("ffd34f")
	sb.border_color = ButtonGlyph.INK
	sb.set_border_width_all(6)
	sb.set_corner_radius_all(20)
	sb.shadow_color = Color(ButtonGlyph.INK, 0.4)
	sb.shadow_offset = Vector2(7, 9)
	sb.content_margin_left = 40
	sb.content_margin_right = 40
	sb.content_margin_top = 12
	sb.content_margin_bottom = 16
	card.add_theme_stylebox_override("panel", sb)
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 38)
	l.add_theme_color_override("font_color", ButtonGlyph.INK)
	card.add_child(l)
	add_child(card)
	card.reset_size()
	var sz := card.get_combined_minimum_size()
	card.size = sz
	card.pivot_offset = sz * 0.5
	var home := Vector2(960 - sz.x * 0.5, 120)
	card.position = home + Vector2(0, -420)
	card.rotation_degrees = 4.0
	var t := create_tween()
	t.tween_property(card, "position", home, 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(card, "rotation_degrees", -1.5, 0.6).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	t.tween_interval(secs)
	t.tween_property(card, "position", home + Vector2(0, -420), 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	t.tween_callback(card.queue_free)
	t.tween_callback(_next_tip)
