class_name PaperUI
extends RefCounted
## Shared look for the menu screens: paper cards with an ink border and
## shadow, outlined titles, grade colors.

const INK := Color("2b1d14")
const PAPER := Color("fffaf0")
const HILITE := Color("ffd34f")
const BG := Color("2a2f6b")
const FAINT := Color("7a6a5a")
const GRADE_COLORS := {"S": Color("e0a020"), "A": Color("3f9a4f"), "B": Color("2f8fb0"),
	"C": Color("e07a30"), "D": Color("9a6b4f"), "F": Color("7a5aa6")}


static func card(bg := PAPER, border := 7, radius := 22, margin := Vector4(40, 10, 40, 14)) -> PanelContainer:
	var c := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = INK
	sb.set_border_width_all(border)
	sb.set_corner_radius_all(radius)
	sb.shadow_color = Color(INK, 0.45)
	sb.shadow_offset = Vector2(8, 10)
	sb.content_margin_left = margin.x
	sb.content_margin_top = margin.y
	sb.content_margin_right = margin.z
	sb.content_margin_bottom = margin.w
	c.add_theme_stylebox_override("panel", sb)
	return c


static func set_card_color(c: PanelContainer, col: Color) -> void:
	(c.get_theme_stylebox("panel") as StyleBoxFlat).bg_color = col


static func label(text: String, size: int, col := INK, align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	return l


const LOGO := "res://assets/sprites/ui/logo.png"


## The game's drawn logo, cropped to the drawing and scaled to `height` px,
## with a soft drop shadow. Pivot is its centre (for pulsing / swaying).
## Falls back to the name in text if the art is missing.
static func logo(height: float) -> Control:
	var box := Control.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tex := load(LOGO) as Texture2D if ResourceLoader.exists(LOGO) else null
	if tex == null:
		var l := title(Game.TITLE.to_upper(), int(height * 0.4))
		l.size = Vector2(1600, height)
		box.size = l.size
		box.add_child(l)
		box.pivot_offset = box.size * 0.5
		return box
	var crop := AtlasTexture.new()
	crop.atlas = tex
	crop.region = Rect2(tex.get_image().get_used_rect())
	var k := height / crop.region.size.y
	box.size = crop.region.size * k
	for shadow in [true, false]:
		var r := TextureRect.new()
		r.texture = crop
		r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		r.size = box.size
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if shadow:
			r.position = Vector2(10, 12) * k * 1.6
			r.modulate = Color(0.1, 0.07, 0.05, 0.55)
		box.add_child(r)
	box.pivot_offset = box.size * 0.5
	return box


## Big yellow outlined title, like the title screen's logo.
static func title(text: String, size := 100) -> Label:
	var l := label(text, size, HILITE, HORIZONTAL_ALIGNMENT_CENTER)
	l.add_theme_color_override("font_outline_color", INK)
	l.add_theme_constant_override("outline_size", maxi(10, size / 4))
	return l


## White outlined text that reads on the blue background.
static func on_bg(text: String, size: int, align := HORIZONTAL_ALIGNMENT_CENTER) -> Label:
	var l := label(text, size, PAPER, align)
	l.add_theme_color_override("font_outline_color", INK)
	l.add_theme_constant_override("outline_size", maxi(6, size / 5))
	return l


static func background(parent: Control) -> void:
	var bg := ColorRect.new()
	bg.color = BG
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(bg)


static func grade_color(g: String) -> Color:
	return GRADE_COLORS.get(g, FAINT)


## "2026-11-20T11:22:54" -> "Nov 20, 2026"
static func pretty_date(iso: String) -> String:
	if iso.length() < 10:
		return "—"
	var months := ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
	var m := clampi(iso.substr(5, 2).to_int(), 1, 12)
	return "%s %d, %s" % [months[m - 1], iso.substr(8, 2).to_int(), iso.substr(0, 4)]
