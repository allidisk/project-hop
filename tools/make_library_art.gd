extends SceneTree
## Draws placeholder art for the library level (set props, held tools and
## cutscene backgrounds) so the level runs before the real drawings exist.
## Never overwrites a file that already exists, so real art is safe.
## Needs a renderer for the text on signs (don't pass --headless):
##   Godot --path . -s res://tools/make_library_art.gd [-- --force]

const SET := "res://assets/sprites/sets/library"
const TOOLS := "res://assets/sprites/props/tools"
const INK := Color("2b1d14")
const PAPER := Color("fffaf0")

var force := false
var made: Array[String] = []
var skipped := 0


# --- drawing helpers -----------------------------------------------------------------

func canvas(w: int, h: int, fill := Color(0, 0, 0, 0)) -> Image:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(fill)
	return img


func rect(img: Image, x: float, y: float, w: float, h: float, col: Color) -> void:
	img.fill_rect(Rect2i(int(x), int(y), int(w), int(h)), col)


func circle(img: Image, cx: float, cy: float, r: float, col: Color) -> void:
	for y in range(maxi(0, int(cy - r)), mini(img.get_height(), int(cy + r) + 1)):
		for x in range(maxi(0, int(cx - r)), mini(img.get_width(), int(cx + r) + 1)):
			if Vector2(x + 0.5 - cx, y + 0.5 - cy).length() <= r:
				img.set_pixel(x, y, col)


func ellipse(img: Image, cx: float, cy: float, rx: float, ry: float, col: Color) -> void:
	for y in range(maxi(0, int(cy - ry)), mini(img.get_height(), int(cy + ry) + 1)):
		for x in range(maxi(0, int(cx - rx)), mini(img.get_width(), int(cx + rx) + 1)):
			var d := Vector2((x + 0.5 - cx) / rx, (y + 0.5 - cy) / ry)
			if d.length() <= 1.0:
				img.set_pixel(x, y, col)


func poly(img: Image, pts: PackedVector2Array, col: Color) -> void:
	var r := Rect2(pts[0], Vector2.ZERO)
	for p in pts:
		r = r.expand(p)
	for y in range(maxi(0, int(r.position.y)), mini(img.get_height(), int(r.end.y) + 1)):
		for x in range(maxi(0, int(r.position.x)), mini(img.get_width(), int(r.end.x) + 1)):
			if Geometry2D.is_point_in_polygon(Vector2(x + 0.5, y + 0.5), pts):
				img.set_pixel(x, y, col)


func line(img: Image, a: Vector2, b: Vector2, w: float, col: Color) -> void:
	var n := int(a.distance_to(b) / maxf(1.0, w * 0.4)) + 1
	for i in n + 1:
		var p := a.lerp(b, float(i) / n)
		circle(img, p.x, p.y, w * 0.5, col)


func rrect(img: Image, x: float, y: float, w: float, h: float, r: float, col: Color) -> void:
	for yy in range(maxi(0, int(y)), mini(img.get_height(), int(y + h))):
		for xx in range(maxi(0, int(x)), mini(img.get_width(), int(x + w))):
			var qx := absf(xx + 0.5 - (x + w * 0.5)) - (w * 0.5 - r)
			var qy := absf(yy + 0.5 - (y + h * 0.5)) - (h * 0.5 - r)
			if Vector2(maxf(qx, 0.0), maxf(qy, 0.0)).length() + minf(maxf(qx, qy), 0.0) - r <= 0.0:
				img.set_pixel(xx, yy, col)


## Ink outline + white paper border around everything opaque (cut-out look).
## The art should leave ~12px of empty margin for it.
func cutout(img: Image, ink := 4.0, paper := 6.0) -> Image:
	var w := img.get_width()
	var h := img.get_height()
	var inf := 1e9
	var d := PackedFloat32Array()
	d.resize(w * h)
	for i in w * h:
		d[i] = 0.0 if img.get_pixel(i % w, i / w).a > 0.5 else inf
	# two-pass chamfer distance (3-4 weights / 3 = pixels)
	for y in h:
		for x in w:
			var i := y * w + x
			var v := d[i]
			if x > 0: v = minf(v, d[i - 1] + 1.0)
			if y > 0:
				v = minf(v, d[i - w] + 1.0)
				if x > 0: v = minf(v, d[i - w - 1] + 1.414)
				if x < w - 1: v = minf(v, d[i - w + 1] + 1.414)
			d[i] = v
	for y in range(h - 1, -1, -1):
		for x in range(w - 1, -1, -1):
			var i := y * w + x
			var v := d[i]
			if x < w - 1: v = minf(v, d[i + 1] + 1.0)
			if y < h - 1:
				v = minf(v, d[i + w] + 1.0)
				if x < w - 1: v = minf(v, d[i + w + 1] + 1.414)
				if x > 0: v = minf(v, d[i + w - 1] + 1.414)
			d[i] = v
	var out := img.duplicate() as Image
	for i in w * h:
		var v := d[i]
		if v <= 0.0:
			continue
		if v <= ink:
			out.set_pixel(i % w, i / w, INK)
		elif v <= ink + paper:
			out.set_pixel(i % w, i / w, PAPER)
	return out


## Renders text into an image (needs the renderer).
func text(t: String, w: int, h: int, size: int, col: Color, outline := 0, ocol := INK) -> Image:
	var vp := SubViewport.new()
	vp.transparent_bg = true
	vp.size = Vector2i(w, h)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var l := Label.new()
	l.text = t
	l.size = Vector2(w, h)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	if outline > 0:
		l.add_theme_constant_override("outline_size", outline)
		l.add_theme_color_override("font_outline_color", ocol)
	l.add_theme_constant_override("line_spacing", -int(size * 0.15))
	vp.add_child(l)
	root.add_child(vp)
	await process_frame
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	img.convert(Image.FORMAT_RGBA8)
	vp.queue_free()
	return img


func stamp(dst: Image, src: Image, x: int, y: int) -> void:
	dst.blend_rect(src, Rect2i(Vector2i.ZERO, src.get_size()), Vector2i(x, y))


func save(dir: String, file: String, img: Image) -> void:
	var path := dir.path_join(file)
	if FileAccess.file_exists(path) and not force:
		skipped += 1
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	img.save_png(ProjectSettings.globalize_path(path))
	made.append(path)


func exists(dir: String, file: String) -> bool:
	return FileAccess.file_exists(dir.path_join(file)) and not force


# --- palette ---------------------------------------------------------------------------

const NAVY := Color("1f2a4d")
const NAVY2 := Color("28366a")
const WOOD := Color("8a5a3b")
const WOOD_D := Color("5e3b26")
const WOOD_L := Color("b07a50")
const LAMP := Color("ffd98a")
const BOOKS := [Color("d8574a"), Color("3aa6a0"), Color("e0b040"), Color("7a5aa6"), Color("5a9a5a"), Color("e07a9a"), Color("4f7fd0")]
const SKY := Color("16204a")


func _initialize() -> void:
	force = "--force" in OS.get_cmdline_user_args()
	seed(7)
	await _tools()
	await _set_props()
	await _backgrounds()
	print("made %d files, kept %d existing" % [made.size(), skipped])
	for m in made:
		print("  ", m)
	quit()


# --- held tools (drawn upright; grip spots match Actions.TOOLS) ------------------------

func _tools() -> void:
	var img: Image
	# broom 90x430, grip (45,130)
	img = canvas(90, 430)
	rect(img, 38, 14, 14, 300, WOOD_L)
	rect(img, 38, 14, 5, 300, WOOD)
	poly(img, PackedVector2Array([Vector2(28, 300), Vector2(62, 300), Vector2(78, 416), Vector2(12, 416)]), Color("e8c45a"))
	for i in 7:
		line(img, Vector2(26 + i * 6, 320), Vector2(16 + i * 10, 412), 2, Color("b8902e"))
	rect(img, 26, 296, 38, 14, Color("d8574a"))
	save(TOOLS, "broom.png", cutout(img))
	# mop 110x430, grip (55,130)
	img = canvas(110, 430)
	rect(img, 48, 14, 14, 300, Color("7fb6d8"))
	rect(img, 34, 300, 42, 18, Color("8a8f9a"))
	for i in 9:
		var x := 22 + i * 8.0
		line(img, Vector2(x + 6, 316), Vector2(x + randf_range(-6, 6), 412 + randf_range(-6, 4)), 9, Color("eef0e8").darkened(randf_range(0.0, 0.12)))
	save(TOOLS, "mop.png", cutout(img))
	# rag 130x100, grip (65,40)
	img = canvas(130, 100)
	poly(img, PackedVector2Array([Vector2(14, 30), Vector2(60, 14), Vector2(116, 26), Vector2(108, 70), Vector2(70, 86), Vector2(18, 76)]), Color("5fa0e0"))
	line(img, Vector2(30, 46), Vector2(96, 40), 4, Color("4a86c4"))
	line(img, Vector2(34, 62), Vector2(92, 58), 4, Color("4a86c4"))
	save(TOOLS, "rag.png", cutout(img))
	# towel 130x190, grip (65,18)
	img = canvas(130, 190)
	rect(img, 16, 14, 98, 164, Color("f4f0e6"))
	for i in 3:
		rect(img, 16, 40 + i * 50, 98, 14, Color("e07a9a"))
	save(TOOLS, "towel.png", cutout(img))
	# spray bottle 140x230, grip (60,120)
	img = canvas(140, 230)
	rrect(img, 30, 92, 70, 124, 18, Color("6fd0e0"))
	rect(img, 30, 150, 70, 40, Color("ffffff"))
	rect(img, 44, 60, 40, 34, Color("e05a5a"))
	poly(img, PackedVector2Array([Vector2(40, 30), Vector2(110, 30), Vector2(124, 46), Vector2(110, 60), Vector2(40, 62)]), Color("e05a5a"))
	poly(img, PackedVector2Array([Vector2(84, 64), Vector2(100, 64), Vector2(96, 112), Vector2(84, 104)]), Color("c04848"))
	save(TOOLS, "spray_bottle.png", cutout(img))
	# trash bag 210x240, grip (105,22)
	img = canvas(210, 240)
	ellipse(img, 105, 140, 88, 86, Color("3b3f4a"))
	poly(img, PackedVector2Array([Vector2(82, 20), Vector2(128, 20), Vector2(116, 66), Vector2(94, 66)]), Color("3b3f4a"))
	ellipse(img, 105, 22, 22, 10, Color("e0b040"))
	line(img, Vector2(64, 110), Vector2(84, 180), 5, Color("555b68"))
	line(img, Vector2(140, 100), Vector2(150, 170), 5, Color("555b68"))
	save(TOOLS, "trash_bag.png", cutout(img))
	# book 150x190, grip (75,160)
	img = canvas(150, 190)
	rect(img, 20, 14, 110, 162, Color("d8574a"))
	rect(img, 20, 14, 16, 162, Color("a84238"))
	rect(img, 50, 50, 60, 12, Color("ffd34f"))
	rect(img, 50, 70, 46, 8, Color("ffd34f"))
	save(TOOLS, "book.png", cutout(img))
	# floor buffer 260x440, grip (130,40)
	img = canvas(260, 440)
	rect(img, 60, 24, 140, 22, Color("2f3440"))
	rect(img, 120, 40, 20, 300, Color("9aa0aa"))
	rrect(img, 30, 330, 200, 70, 30, Color("d8574a"))
	ellipse(img, 130, 404, 104, 22, Color("2f3440"))
	rect(img, 70, 350, 120, 12, Color("ffd34f"))
	save(TOOLS, "buffer.png", cutout(img))


# --- the set --------------------------------------------------------------------------

func _book_spines(img: Image, x0: float, x1: float, y_bottom: float, max_h: float) -> void:
	var x := x0
	while x < x1 - 14:
		var bw := randf_range(14, 26)
		var bh := randf_range(max_h * 0.65, max_h)
		var c: Color = BOOKS[randi() % BOOKS.size()]
		if randf() < 0.15 and x + bh < x1:
			# a book lying down
			rect(img, x, y_bottom - bw, bh, bw, c)
			rect(img, x, y_bottom - bw * 0.6, bh, 3, c.darkened(0.3))
			x += bh + 2
			continue
		rect(img, x, y_bottom - bh, bw - 2, bh, c)
		rect(img, x + 3, y_bottom - bh + 10, bw - 8, 4, c.lightened(0.35))
		rect(img, x + 3, y_bottom - 18, bw - 8, 4, c.lightened(0.35))
		x += bw


func _set_props() -> void:
	var img: Image
	# wall 1200x360 (fills the back; no border)
	if not exists(SET, "wall.png"):
		img = canvas(1200, 360, NAVY)
		for i in 60:
			rect(img, i * 20, 0, 9, 270, NAVY2)
		rect(img, 0, 262, 1200, 98, WOOD_D)
		rect(img, 0, 262, 1200, 10, WOOD_L)
		for i in 20:
			rrect(img, 10 + i * 60, 286, 44, 56, 6, WOOD)
		save(SET, "wall.png", img)
	# floor tile 256x256 (tiled)
	if not exists(SET, "floor.png"):
		img = canvas(256, 256, Color("6b5a8a"))
		rect(img, 0, 0, 128, 128, Color("8a7aa8"))
		rect(img, 128, 128, 128, 128, Color("8a7aa8"))
		save(SET, "floor.png", img)
	# window 240x420 (arched, night sky in the panes)
	if not exists(SET, "window.png"):
		img = canvas(240, 420)
		rrect(img, 12, 12, 216, 396, 100, WOOD)
		rrect(img, 30, 30, 180, 360, 86, SKY)
		for i in 9:
			circle(img, randf_range(46, 194), randf_range(60, 360), randf_range(2, 4), Color("fff6c0"))
		rect(img, 116, 30, 8, 360, WOOD)
		rect(img, 30, 200, 180, 8, WOOD)
		rect(img, 4, 392, 232, 22, WOOD_L)
		save(SET, "window.png", cutout(img))
	# moon 160x160 with a sleepy face
	if not exists(SET, "moon.png"):
		img = canvas(160, 160)
		circle(img, 80, 80, 66, Color("fff0b0"))
		circle(img, 56, 60, 10, Color("f0dc90"))
		circle(img, 104, 108, 14, Color("f0dc90"))
		line(img, Vector2(56, 82), Vector2(72, 86), 5, INK)
		line(img, Vector2(92, 86), Vector2(108, 82), 5, INK)
		ellipse(img, 82, 108, 9, 6, Color("d87a6a"))
		save(SET, "moon.png", cutout(img))
	# smudge 90x70 (window grime; spraying cleans it)
	if not exists(SET, "smudge.png"):
		img = canvas(90, 70)
		for i in 6:
			ellipse(img, randf_range(26, 64), randf_range(24, 46), randf_range(10, 22), randf_range(8, 14), Color(0.55, 0.52, 0.42, 1))
		save(SET, "smudge.png", img)
	# clock face 260x260 + hands (hands drawn pointing up, pivot at the bottom centre)
	if not exists(SET, "clock.png"):
		img = canvas(260, 260)
		circle(img, 130, 130, 112, WOOD)
		circle(img, 130, 130, 98, PAPER)
		for i in 12:
			var a := TAU * i / 12.0
			var p := Vector2(130, 130) + Vector2(sin(a), -cos(a)) * 82.0
			circle(img, p.x, p.y, 9 if i % 3 == 0 else 5, INK)
		circle(img, 130, 130, 8, INK)
		save(SET, "clock.png", cutout(img))
	if not exists(SET, "clock_hour.png"):
		img = canvas(30, 80)
		poly(img, PackedVector2Array([Vector2(15, 4), Vector2(26, 66), Vector2(15, 76), Vector2(4, 66)]), INK)
		save(SET, "clock_hour.png", img)
	if not exists(SET, "clock_minute.png"):
		img = canvas(24, 110)
		poly(img, PackedVector2Array([Vector2(12, 2), Vector2(20, 96), Vector2(12, 106), Vector2(4, 96)]), Color("d8574a"))
		save(SET, "clock_minute.png", img)
	# bookshelf 400x560
	if not exists(SET, "bookshelf.png"):
		img = canvas(400, 560)
		rect(img, 14, 14, 372, 532, WOOD_D)
		rect(img, 14, 14, 372, 28, WOOD)
		for s in 4:
			var y := 160.0 + s * 124.0
			_book_spines(img, 34, 366, y, 104)
			rect(img, 26, y, 348, 16, WOOD)
		rect(img, 14, 14, 20, 532, WOOD)
		rect(img, 366, 14, 20, 532, WOOD)
		save(SET, "bookshelf.png", cutout(img))
	# hanging lamp 150x360, pivot at the top (cord)
	if not exists(SET, "lamp.png"):
		img = canvas(150, 360)
		rect(img, 72, 12, 6, 250, INK)
		poly(img, PackedVector2Array([Vector2(48, 250), Vector2(102, 250), Vector2(136, 330), Vector2(14, 330)]), Color("3a7a5a"))
		ellipse(img, 75, 334, 40, 14, LAMP)
		save(SET, "lamp.png", cutout(img))
	# signs and posters (with text)
	if not exists(SET, "sign_quiet.png"):
		img = canvas(360, 150)
		rrect(img, 12, 12, 336, 126, 18, Color("ffd34f"))
		stamp(img, await text("QUIET\nPLEASE", 336, 126, 50, INK), 12, 12)
		save(SET, "sign_quiet.png", cutout(img))
	if not exists(SET, "sign_wet.png"):
		img = canvas(180, 270)
		poly(img, PackedVector2Array([Vector2(90, 12), Vector2(166, 256), Vector2(14, 256)]), Color("ffd34f"))
		stamp(img, await text("CAUTION\nWET\nFLOOR", 120, 120, 20, INK), 30, 126)
		circle(img, 90, 76, 18, INK)
		save(SET, "sign_wet.png", cutout(img))
	if not exists(SET, "poster_read.png"):
		img = canvas(230, 310)
		rect(img, 12, 12, 206, 286, Color("e07a9a"))
		stamp(img, await text("READ!", 206, 110, 64, PAPER, 14), 12, 26)
		rect(img, 50, 170, 130, 96, Color("4f7fd0"))
		rect(img, 112, 170, 6, 96, Color("2f5fb0"))
		save(SET, "poster_read.png", cutout(img))
	if not exists(SET, "poster_overdue.png"):
		img = canvas(230, 310)
		rect(img, 12, 12, 206, 286, Color("3aa6a0"))
		stamp(img, await text("OVERDUE?\n\nWE\nKNOW.", 206, 286, 38, PAPER, 10), 12, 12)
		save(SET, "poster_overdue.png", cutout(img))
	# reading table 440x210 + desk lamp + smudge
	if not exists(SET, "table.png"):
		img = canvas(440, 210)
		rect(img, 14, 40, 412, 30, WOOD_L)
		rect(img, 14, 64, 412, 12, WOOD)
		rect(img, 40, 70, 24, 126, WOOD)
		rect(img, 376, 70, 24, 126, WOOD)
		save(SET, "table.png", cutout(img))
	if not exists(SET, "desk_lamp.png"):
		img = canvas(130, 160)
		rect(img, 40, 130, 50, 16, Color("c9a040"))
		rect(img, 60, 70, 10, 64, Color("c9a040"))
		poly(img, PackedVector2Array([Vector2(16, 70), Vector2(30, 30), Vector2(100, 30), Vector2(114, 70)]), Color("3a8a5a"))
		ellipse(img, 65, 72, 40, 8, LAMP)
		save(SET, "desk_lamp.png", cutout(img))
	if not exists(SET, "table_smudge.png"):
		img = canvas(90, 34)
		for i in 4:
			ellipse(img, randf_range(24, 66), randf_range(12, 22), randf_range(10, 20), randf_range(5, 9), Color("6a5030"))
		save(SET, "table_smudge.png", img)
	# book cart 360x300 + book piles
	if not exists(SET, "book_cart.png"):
		img = canvas(360, 300)
		rect(img, 24, 70, 312, 18, Color("7f8a9a"))
		rect(img, 24, 170, 312, 18, Color("7f8a9a"))
		rect(img, 30, 30, 14, 230, Color("5f6a7a"))
		rect(img, 316, 30, 14, 230, Color("5f6a7a"))
		_book_spines(img, 50, 310, 170, 80)
		circle(img, 60, 262, 24, INK)
		circle(img, 300, 262, 24, INK)
		circle(img, 60, 262, 10, Color("9aa0aa"))
		circle(img, 300, 262, 10, Color("9aa0aa"))
		save(SET, "book_cart.png", cutout(img))
	if not exists(SET, "book_pile.png"):
		img = canvas(150, 110)
		for i in 4:
			var c: Color = BOOKS[(i * 3 + 1) % BOOKS.size()]
			var y := 82.0 - i * 18.0
			var poly_pts := PackedVector2Array()
			var cx := 75.0 + randf_range(-14, 14)
			var ang := randf_range(-0.2, 0.2)
			for p in [Vector2(-48, -9), Vector2(48, -9), Vector2(48, 9), Vector2(-48, 9)]:
				poly_pts.append(Vector2(cx, y) + p.rotated(ang))
			poly(img, poly_pts, c)
		save(SET, "book_pile.png", cutout(img))
	# trash pile 160x100
	if not exists(SET, "trash_pile.png"):
		img = canvas(160, 100)
		circle(img, 50, 64, 24, Color("e8e2d0"))
		circle(img, 92, 58, 28, Color("d8d2c0"))
		rrect(img, 108, 40, 30, 46, 6, Color("d8574a"))
		circle(img, 70, 78, 16, Color("c8c2b0"))
		line(img, Vector2(36, 60), Vector2(62, 70), 3, Color("a8a290"))
		line(img, Vector2(80, 50), Vector2(104, 64), 3, Color("a8a290"))
		save(SET, "trash_pile.png", cutout(img))
	# dust bunny 120x90 (with eyes)
	if not exists(SET, "dust.png"):
		img = canvas(120, 90)
		for i in 10:
			circle(img, randf_range(34, 86), randf_range(34, 62), randf_range(14, 22), Color("a9a2b4").lightened(randf_range(0, 0.15)))
		circle(img, 50, 44, 8, PAPER)
		circle(img, 72, 44, 8, PAPER)
		circle(img, 52, 45, 4, INK)
		circle(img, 74, 45, 4, INK)
		save(SET, "dust.png", cutout(img, 3, 4))
	# spill puddle 220x90 (lies flat on the floor)
	if not exists(SET, "spill.png"):
		img = canvas(220, 90)
		ellipse(img, 110, 45, 92, 30, Color("7ec8e0"))
		ellipse(img, 60, 34, 34, 18, Color("7ec8e0"))
		ellipse(img, 150, 58, 30, 14, Color("7ec8e0"))
		ellipse(img, 90, 38, 26, 7, Color("c8f0ff"))
		save(SET, "spill.png", img)
	# sparkle 70x70
	if not exists(SET, "sparkle.png"):
		img = canvas(70, 70)
		poly(img, PackedVector2Array([Vector2(35, 4), Vector2(42, 28), Vector2(66, 35), Vector2(42, 42), Vector2(35, 66), Vector2(28, 42), Vector2(4, 35), Vector2(28, 28)]), Color("fff6c0"))
		save(SET, "sparkle.png", img)
	# mop bucket 200x200
	if not exists(SET, "bucket.png"):
		img = canvas(200, 200)
		poly(img, PackedVector2Array([Vector2(30, 60), Vector2(170, 60), Vector2(152, 176), Vector2(48, 176)]), Color("ffd34f"))
		rect(img, 24, 54, 152, 16, Color("e0b040"))
		ellipse(img, 100, 62, 66, 8, Color("7ec8e0"))
		line(img, Vector2(40, 60), Vector2(100, 14), 5, INK)
		line(img, Vector2(100, 14), Vector2(160, 60), 5, INK)
		circle(img, 64, 184, 12, INK)
		circle(img, 136, 184, 12, INK)
		save(SET, "bucket.png", cutout(img))
	# owl 160x180
	if not exists(SET, "owl.png"):
		img = canvas(160, 180)
		ellipse(img, 80, 104, 56, 64, Color("8a6a4a"))
		ellipse(img, 80, 118, 36, 42, Color("d8c0a0"))
		poly(img, PackedVector2Array([Vector2(30, 52), Vector2(44, 24), Vector2(60, 50)]), Color("8a6a4a"))
		poly(img, PackedVector2Array([Vector2(100, 50), Vector2(116, 24), Vector2(130, 52)]), Color("8a6a4a"))
		circle(img, 60, 74, 18, PAPER)
		circle(img, 100, 74, 18, PAPER)
		circle(img, 62, 76, 8, INK)
		circle(img, 98, 76, 8, INK)
		poly(img, PackedVector2Array([Vector2(72, 92), Vector2(88, 92), Vector2(80, 106)]), Color("e0b040"))
		save(SET, "owl.png", cutout(img))
	# sleeping cat 190x120
	if not exists(SET, "cat.png"):
		img = canvas(190, 120)
		ellipse(img, 96, 76, 70, 32, Color("e8a050"))
		circle(img, 46, 64, 28, Color("e8a050"))
		poly(img, PackedVector2Array([Vector2(24, 50), Vector2(28, 22), Vector2(46, 40)]), Color("e8a050"))
		poly(img, PackedVector2Array([Vector2(48, 38), Vector2(62, 18), Vector2(70, 44)]), Color("e8a050"))
		line(img, Vector2(34, 64), Vector2(44, 66), 4, INK)
		line(img, Vector2(52, 66), Vector2(62, 64), 4, INK)
		line(img, Vector2(160, 80), Vector2(176, 50), 12, Color("e8a050"))
		for i in 3:
			rect(img, 90 + i * 22, 50, 8, 26, Color("c88030"))
		save(SET, "cat.png", cutout(img))


# --- cutscene backgrounds (960x540, no border) ------------------------------------------

func _backgrounds() -> void:
	var img: Image
	if not exists(SET, "bg_hop_room.png"):
		img = canvas(960, 540, Color("2a2550"))
		rect(img, 0, 400, 960, 140, Color("3a3060"))
		rrect(img, 560, 70, 260, 200, 10, Color("15183a"))
		circle(img, 720, 140, 34, Color("fff0b0"))
		rect(img, 686, 70, 8, 200, Color("4a4080"))
		rect(img, 560, 166, 260, 8, Color("4a4080"))
		rrect(img, 60, 300, 420, 140, 24, Color("4f7fd0"))
		rrect(img, 60, 270, 120, 70, 24, PAPER)
		rrect(img, 520, 360, 120, 70, 10, Color("d8574a"))
		stamp(img, await text("9:14", 120, 70, 44, Color("ff5050")), 520, 360)
		save(SET, "bg_hop_room.png", img)
	if not exists(SET, "bg_library_door.png"):
		img = canvas(960, 540, SKY)
		for i in 40:
			circle(img, randf_range(0, 960), randf_range(0, 240), randf_range(1.5, 3.5), Color("fff6c0"))
		rect(img, 140, 160, 680, 380, Color("6a5a8a"))
		poly(img, PackedVector2Array([Vector2(110, 170), Vector2(480, 50), Vector2(850, 170)]), Color("4a3f6a"))
		for i in 4:
			rect(img, 190 + i * 170, 200, 40, 340, Color("8a7aa8"))
		rrect(img, 400, 330, 160, 210, 70, WOOD_D)
		ellipse(img, 480, 330, 70, 60, LAMP)
		rect(img, 300, 190, 360, 56, Color("ffd34f"))
		stamp(img, await text("CITY LIBRARY", 360, 56, 40, INK), 300, 190)
		rect(img, 0, 520, 960, 20, Color("3a3050"))
		save(SET, "bg_library_door.png", img)
	if not exists(SET, "bg_library_dawn.png"):
		img = canvas(960, 540, Color("ffb27a"))
		for i in 6:
			rect(img, 0, i * 40, 960, 40, Color("ffb27a").lerp(Color("ffe2a0"), i / 6.0))
		circle(img, 480, 250, 80, Color("fff0b0"))
		rect(img, 0, 300, 960, 240, Color("8a5a6a"))
		for i in 5:
			rect(img, 40 + i * 190, 330, 150, 210, WOOD_D)
			_book_spines(img, 52 + i * 190, 180 + i * 190, 430, 80)
			_book_spines(img, 52 + i * 190, 180 + i * 190, 530, 80)
		save(SET, "bg_library_dawn.png", img)
