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


func show_results(judge: Judge, failed: bool) -> void:
	bar.visible = false
	if _center_tween:
		_center_tween.kill()
	center_label.modulate.a = 1.0
	center_label.add_theme_color_override("font_color", Judge.RANK_COLORS[judge.rank])
	center_label.add_theme_font_size_override("font_size", 64)
	var c := judge.counts
	center_label.text = "%s\n%s   score %d   best combo %d\nperfect %d  great %d  ok %d  miss %d\n\n[ press any button ]" % [
		"TRY AGAIN..." if failed else "SONG CLEAR!", Judge.RANK_NAMES[judge.rank], judge.score,
		judge.max_combo, c.get("perfect", 0), c.get("great", 0), c.get("ok", 0), c.get("miss", 0),
	]
