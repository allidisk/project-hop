class_name ButtonGlyph
extends RefCounted
## Controller-agnostic button icons: a 4-dot diamond with the pressed
## position lit (works for Xbox, PlayStation, Switch and keyboard alike),
## and pill shapes for the shoulder buttons.

const INK := Color("2b1d14")
const COLORS := {
	"north": Color("8fd14f"), "east": Color("ff7a45"), "south": Color("3fc1c9"),
	"west": Color("e85fb0"), "l": Color("c9b79c"), "r": Color("c9b79c"),
}
const DIRS := {"north": Vector2(0, -1), "east": Vector2(1, 0), "south": Vector2(0, 1), "west": Vector2(-1, 0)}


static func draw(ci: CanvasItem, c: Vector2, btn: String, r: float, alpha := 1.0) -> void:
	var ink := Color(INK, alpha)
	var col: Color = COLORS.get(btn, Color.WHITE)
	col.a = alpha
	if DIRS.has(btn):
		for d: String in DIRS:
			if d != btn:
				ci.draw_circle(c + DIRS[d] * r * 0.62, r * 0.2, Color(INK, 0.35 * alpha))
		var hp: Vector2 = c + DIRS[btn] * r * 0.62
		ci.draw_circle(hp, r * 0.5, ink)
		ci.draw_circle(hp, r * 0.4, col)
	else:
		var sb := StyleBoxFlat.new()
		sb.bg_color = col
		sb.border_color = ink
		sb.set_border_width_all(4)
		sb.set_corner_radius_all(int(r * 0.45))
		ci.draw_style_box(sb, Rect2(c - Vector2(r, r * 0.45), Vector2(r * 2.0, r * 0.9)))
		ci.draw_string(ThemeDB.fallback_font, Vector2(c.x - r, c.y + r * 0.3), btn.to_upper(),
			HORIZONTAL_ALIGNMENT_CENTER, r * 2.0, int(r * 0.9), ink)
