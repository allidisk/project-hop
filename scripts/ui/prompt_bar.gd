class_name PromptBar
extends Control
## The bar along the bottom of the screen: shows the current half-phrase
## (teacher's call or your response) with a moving beat cursor.

var beat := 0.0
var phrase: Chart.Phrase
## Dope: Binn has stepped aside; the whole line is for freestyle.
var dope := false
## Recent freestyle presses: [beat, on_beat].
var marks: Array = []


func add_mark(b: float, on_beat: bool) -> void:
	marks.append([b, on_beat])
	while marks.size() > 48:
		marks.pop_front()


func _star(c: Vector2, r: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 8:
		var a := i * PI / 4.0 - PI / 2.0
		pts.append(c + Vector2(cos(a), sin(a)) * (r if i % 2 == 0 else r * 0.4))
	draw_colored_polygon(pts, col)

const PAD_LEFT := 150.0
const PAD_RIGHT := 50.0


func _draw() -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1.0, 0.98, 0.92, 0.94)
	sb.border_color = ButtonGlyph.INK
	sb.set_border_width_all(5)
	sb.set_corner_radius_all(26)
	draw_style_box(sb, Rect2(Vector2.ZERO, size))
	if phrase == null:
		return

	var is_call := beat < phrase.response_start
	var start := phrase.call_start if is_call else phrase.response_start
	var notes: Array[Chart.Note] = phrase.teacher if is_call else phrase.player
	if dope and is_call:
		notes = []  # Binn has stepped aside: nothing to copy, just flow
	var w := size.x - PAD_LEFT - PAD_RIGHT
	var cy := size.y * 0.5
	var font := ThemeDB.fallback_font

	if dope:
		draw_string(font, Vector2(14, cy + 12), "FREE!", HORIZONTAL_ALIGNMENT_LEFT, -1, 34, Judge.RANK_COLORS[Judge.Rank.DOPE])
		draw_string(font, Vector2(PAD_LEFT, 40), "DOPE: FREESTYLE ON THE BEAT", HORIZONTAL_ALIGNMENT_LEFT, -1, 24,
			Color(Judge.RANK_COLORS[Judge.Rank.DOPE], 0.8))
	else:
		draw_string(font, Vector2(24, cy + 14), "TEACH" if is_call else "YOU!",
			HORIZONTAL_ALIGNMENT_LEFT, -1, 38, Color("e86f4f") if is_call else Color("4fa3e8"))

	var steps := int(phrase.length * 2.0)
	for i in steps + 1:
		var x := PAD_LEFT + w * i / steps
		var major := i % 2 == 0
		var hh := 34.0 if major else 14.0
		draw_line(Vector2(x, cy - hh), Vector2(x, cy + hh), Color(ButtonGlyph.INK, 0.5 if major else 0.2), 3.0)

	for n in notes:
		var x := PAD_LEFT + w * (n.beat - start) / phrase.length
		var alpha := 0.35 if n.judged else (0.45 if dope else 1.0)  # optional while Dope
		if n.judged and Judge.GRADE_COLORS.has(n.grade):
			draw_circle(Vector2(x, cy), 46.0, Color(Judge.GRADE_COLORS[n.grade], 0.5))
		ButtonGlyph.draw(self, Vector2(x, cy), n.button, 36.0, alpha)

	# Pickups: player notes that start inside the teacher's half show up at the
	# end of the teacher's bar, ringed in the player's colour, so they're seen coming.
	if is_call:
		for n in phrase.player:
			if n.beat >= phrase.response_start:
				break
			var x := PAD_LEFT + w * (n.beat - start) / phrase.length
			var col := Color("4fa3e8")
			if n.judged and Judge.GRADE_COLORS.has(n.grade):
				col = Judge.GRADE_COLORS[n.grade]
			draw_arc(Vector2(x, cy), 44.0, 0.0, TAU, 40, col, 7.0)
			draw_string(font, Vector2(x - 40, cy - 52), "YOU!", HORIZONTAL_ALIGNMENT_CENTER, 80, 24, col)
			ButtonGlyph.draw(self, Vector2(x, cy), n.button, 36.0, 0.35 if n.judged else 1.0)

	# Freestyle marks: a star where you freestyled on the beat, a dot where you didn't.
	for m: Array in marks:
		var mb: float = m[0]
		if mb < start or mb > start + phrase.length:
			continue
		var x := PAD_LEFT + w * (mb - start) / phrase.length
		if m[1]:
			_star(Vector2(x, cy - 50), 13.0, Judge.RANK_COLORS[Judge.Rank.DOPE])
		else:
			draw_circle(Vector2(x, cy - 50), 6.0, Color(ButtonGlyph.INK, 0.4))

	var cx := PAD_LEFT + w * clampf((beat - start) / phrase.length, 0.0, 1.0)
	draw_line(Vector2(cx, 14), Vector2(cx, size.y - 14), ButtonGlyph.INK, 6.0)
