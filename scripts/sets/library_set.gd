extends StageSet
## Overnight Maintenance: the city library after closing.
##
## Gags:
## - Every good player hit on a cleaning move clears one bit of mess:
##   sweep = dust bunnies, mop = spills, wipe/dry = table smudges,
##   spray = window grime, bag = trash piles, sort = book piles,
##   wax = the floor gets shinier.
## - The wall clock runs from 9:14 PM to 5:00 AM across the song.
## - Lamps swing, dust bunnies hop, the QUIET PLEASE sign jumps on each bar,
##   the owl head-bobs, and the cat wakes up when you hit DOPE.

const CLOCK_START := 21.0 + 14.0 / 60.0   # 9:14 PM
const CLOCK_END := 29.0                    # 5:00 AM

var _mess := {}          # act -> Array[PaperPart] still dirty
var _floor_mat: StandardMaterial3D
var _floor_base := Color.WHITE
var _shine := 0.0
var _lamps: Array[PaperPart] = []
var _glows: Array[MeshInstance3D] = []
var _dust: Array[PaperPart] = []
var _sign: PaperPart
var _wet_sign: PaperPart
var _owl: PaperPart
var _cat: PaperPart
var _moon: PaperPart
var _hour: PaperPart
var _minute: PaperPart
var _shelves: Array[PaperPart] = []
var _piles: Array[PaperPart] = []
var _rank := 1
var _sign_tilt := 0.0
var _last_bar := -99


func background_color() -> Color:
	return Color("141b38")


func build() -> void:
	# Floor: tiled checker, gets shinier with every wax hit.
	var floor_mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(24, 11)
	floor_mi.mesh = pm
	floor_mi.position = Vector3(0, 0, 0.5)
	_floor_mat = StandardMaterial3D.new()
	_floor_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var ft := tex("floor")
	if ft:
		_floor_mat.albedo_texture = ft
		_floor_mat.uv1_scale = Vector3(24.0 / 1.6, 11.0 / 1.6, 1)
	_floor_base = Color(0.78, 0.78, 0.82)
	_floor_mat.albedo_color = _floor_base
	floor_mi.material_override = _floor_mat
	add_child(floor_mi)

	# Back wall, windows, moon, grime.
	prop("wall", 7.2, Vector3(0, 0, -4.6))
	for x in [-4.45, 0.0, 4.45]:
		prop("window", 3.0, Vector3(x, 1.0, -4.5))
	_moon = prop("moon", 0.95, Vector3(0.3, 2.95, -4.44), Vector2(0.5, 0.5))
	var grime: Array = []
	for i in 6:
		var wx: float = [-4.45, 4.45][i % 2]
		var g := prop("smudge", randf_range(0.3, 0.45), Vector3(wx + randf_range(-0.45, 0.45), randf_range(1.6, 3.6), -4.42), Vector2(0.5, 0.5))
		if g:
			g.rotation_degrees.z = randf_range(-30, 30)
			grime.append(g)
	_mess["spray"] = grime

	# Clock (hands pivot at their bottom centre = clock centre).
	var clock := prop("clock", 0.95, Vector3(-2.3, 4.0, -4.45), Vector2(0.5, 0.5))
	if clock:
		_hour = prop("clock_hour", 0.27, Vector3(-2.3, 4.0, -4.43), Vector2(0.5, 0.95))
		_minute = prop("clock_minute", 0.38, Vector3(-2.3, 4.0, -4.42), Vector2(0.5, 0.95))
	_sign = prop("sign_quiet", 0.55, Vector3(2.0, 3.55, -4.44), Vector2(0.5, 1.0))
	prop("poster_read", 1.0, Vector3(-6.4, 3.4, -4.44))
	prop("poster_overdue", 1.0, Vector3(6.4, 3.4, -4.44))

	# Bookshelves, the owl on top of one.
	for x in [-6.6, -2.3, 2.3, 6.6]:
		var s := prop("bookshelf", 3.2, Vector3(x, 0, -3.2))
		if s:
			s.wrap = 8.0
			_shelves.append(s)
	_owl = prop("owl", 0.62, Vector3(2.9, 3.18, -3.1))

	# Hanging lamps with soft glows.
	for x in [-3.2, 0.0, 3.2]:
		var l := prop("lamp", 1.7, Vector3(x, 6.0, -1.6), Vector2(0.5, 0.0))
		if l:
			_lamps.append(l)
			_glows.append(glow(Vector3(x, 4.3, -1.55), 1.3, Color(1.0, 0.85, 0.5, 0.5)))

	# Reading table (wipe/dry), book cart (sort), bucket, trash.
	var table := prop("table", 1.0, Vector3(-4.0, 0, -1.0))
	prop("desk_lamp", 0.55, Vector3(-4.6, 0.8, -0.98))
	if table:
		glow(Vector3(-4.6, 0.95, -0.9), 0.7, Color(1.0, 0.85, 0.5, 0.45))
	var smudges: Array = []
	for i in 4:
		var sm := prop("table_smudge", 0.14, Vector3(-4.3 + i * 0.4, 0.82, -0.9), Vector2(0.5, 0.5))
		if sm:
			smudges.append(sm)
	_mess["wipe"] = smudges
	_mess["dry"] = smudges   # wipe and dry share the table

	prop("book_cart", 1.2, Vector3(4.3, 0, -1.2))
	_cat = prop("cat", 0.42, Vector3(4.15, 1.17, -1.15))
	var books: Array = []
	for pos in [Vector3(3.3, 0, -0.5), Vector3(5.3, 0, -0.2), Vector3(-3.4, 0.82, -0.93), Vector3(-5.4, 0, -0.3)]:
		var b := prop("book_pile", 0.42, pos)
		if b:
			books.append(b)
			_piles.append(b)
	_mess["sort"] = books

	prop("bucket", 0.68, Vector3(2.95, 0, -0.35))
	var trash: Array = []
	for pos in [Vector3(-2.9, 0, 0.45), Vector3(3.5, 0, 0.6), Vector3(-0.2, 0, -0.9), Vector3(-5.5, 0, 0.4)]:
		var t := prop("trash_pile", 0.45, pos)
		if t:
			trash.append(t)
			_piles.append(t)
	_mess["bag"] = trash

	# Spills lie flat on the floor.
	var spills: Array = []
	for pos in [Vector3(0.4, 0.012, 0.9), Vector3(-1.2, 0.012, 1.1), Vector3(2.7, 0.012, 1.0)]:
		var sp := prop("spill", 0.5, pos, Vector2(0.5, 0.5))
		if sp:
			sp.rotation_degrees.x = -90.0
			spills.append(sp)
	_mess["mop"] = spills
	_wet_sign = prop("sign_wet", 0.75, Vector3(0.0, 0, -0.9))
	if _wet_sign:
		_wet_sign.scale = Vector3.ONE * 0.01
		_wet_sign.visible = false

	# Dust bunnies around the stage floor.
	var dust: Array = []
	for i in 6:
		var d := prop("dust", 0.3, Vector3(-3.4 + i * 1.3 + randf_range(-0.2, 0.2), 0, 0.35 + randf_range(0.0, 0.6)))
		if d:
			d.rotation_degrees.y = randf_range(-15, 15)
			dust.append(d)
			_dust.append(d)
	_mess["sweep"] = dust
	_mess["wax"] = []


func tick(delta: float) -> void:
	var b := beat
	var ph := b * PI
	# Clock: 9:14 PM -> 5:00 AM over the song.
	var hours := lerpf(CLOCK_START, CLOCK_END, clampf(progress, 0.0, 1.0))
	if _hour:
		_hour.rotation_degrees.z = -fmod(hours, 12.0) / 12.0 * 360.0
	if _minute:
		_minute.rotation_degrees.z = -fmod(hours, 1.0) * 360.0
	# Lamps swing on a two-beat pendulum; glows breathe with the groove and rank.
	for i in _lamps.size():
		_lamps[i].rotation_degrees.z = sin(ph * 0.5 + i * 1.3) * (4.0 + _rank * 1.5)
		var hit := pow(1.0 - fposmod(b, 1.0), 3.0)
		var g := _glows[i]
		var m := g.material_override as StandardMaterial3D
		m.albedo_color.a = 0.32 + 0.1 * _rank + 0.18 * hit
		g.position.x = _lamps[i].position.x + sin(deg_to_rad(_lamps[i].rotation_degrees.z)) * 1.7
	# Dust bunnies hop on alternating beats.
	for i in _dust.size():
		var d := _dust[i]
		if not is_instance_valid(d) or not d.visible:
			continue
		var f := fposmod(b + (0.5 if i % 2 else 0.0), 1.0)
		d.position.y = absf(sin(f * PI)) * 0.12
		d.scale = Vector3(1.0 + 0.15 * (1.0 - f), 1.0 - 0.12 * (1.0 - f), 1.0)
	# Book and trash piles squash on the beat.
	for p in _piles:
		if is_instance_valid(p) and p.visible:
			var f := fposmod(b, 1.0)
			p.scale = Vector3(1.0 + 0.08 * pow(1.0 - f, 2.0), 1.0 - 0.08 * pow(1.0 - f, 2.0), 1.0)
	# QUIET PLEASE jumps on every bar (and droops after a rank drop).
	var bar := floori(b / 4.0)
	if _sign:
		if bar != _last_bar and b >= 0.0:
			_last_bar = bar
			var t := create_tween()
			t.tween_property(_sign, "position:y", 3.75, 0.08).set_ease(Tween.EASE_OUT)
			t.tween_property(_sign, "position:y", 3.55, 0.18).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
		_sign_tilt = move_toward(_sign_tilt, 0.0, delta * 6.0)
		_sign.rotation_degrees.z = sin(ph) * 3.0 + _sign_tilt
	# Owl head-bob; moon nods; shelves breathe.
	if _owl:
		_owl.rotation_degrees.z = sin(ph) * (6.0 + 4.0 * _rank)
		_owl.scale.y = 1.0 - 0.06 * pow(1.0 - fposmod(b, 1.0), 2.0)
	if _moon:
		_moon.rotation_degrees.z = sin(ph * 0.5) * 8.0
	for i in _shelves.size():
		_shelves[i].curl = sin(ph * 0.5 + i) * 3.0
	# The cat sleeps until you're DOPE, then bops along.
	if _cat:
		if _rank >= Judge.Rank.DOPE:
			_cat.position.y = 1.17 + absf(sin(ph)) * 0.12
			_cat.rotation_degrees.z = sin(ph) * 10.0
		else:
			_cat.position.y = 1.17
			_cat.rotation_degrees.z = 0.0
			_cat.scale.y = 1.0 + sin(b * 0.6) * 0.03
	# Waxed floor shine.
	_floor_mat.albedo_color = _floor_base.lerp(Color(1.08, 1.06, 1.12), _shine)


func on_note(note: Chart.Note, who: String, grade: String) -> void:
	if who != "player" or note.act.is_empty() or grade not in ["perfect", "great", "ok"]:
		return
	if note.act == "wax":
		_shine = minf(1.0, _shine + 0.12)
		var pp := player.global_position if player else Vector3.ZERO
		for i in 3:
			_sparkle(pp + Vector3(randf_range(-1.6, 1.6), 0.05, randf_range(0.2, 1.8)))
		return
	var list: Array = _mess.get(note.act, [])
	while not list.is_empty() and not is_instance_valid(list[0]):
		list.pop_front()
	if list.is_empty():
		if player:
			_sparkle(player.global_position + Vector3(randf_range(-0.6, 0.6), randf_range(0.8, 1.8), 0.3))
		return
	var item: PaperPart = list.pop_front()
	_poof(item)
	if note.act == "mop" and _wet_sign and not _wet_sign.visible:
		_wet_sign.visible = true
		var t := create_tween()
		t.tween_property(_wet_sign, "scale", Vector3.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func on_rank(old_rank: int, new_rank: int) -> void:
	_rank = new_rank
	if new_rank < old_rank:
		_sign_tilt = 18.0


## Clean an item away with a pop and some sparkles.
func _poof(item: PaperPart) -> void:
	var at := item.global_position + Vector3(0, 0.15, 0.05)
	for i in 4:
		_sparkle(at + Vector3(randf_range(-0.3, 0.3), randf_range(0.0, 0.35), 0.05))
	var t := create_tween()
	t.tween_property(item, "scale", item.scale * 1.3, 0.07)
	t.tween_property(item, "scale", Vector3.ONE * 0.01, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	t.tween_callback(item.hide)


func _sparkle(at: Vector3) -> void:
	var s := prop("sparkle", randf_range(0.16, 0.28), at, Vector2(0.5, 0.5))
	if s == null:
		return
	s.layer = 8
	var t := create_tween().set_parallel(true)
	t.tween_property(s, "position:y", at.y + randf_range(0.3, 0.6), 0.5).set_ease(Tween.EASE_OUT)
	t.tween_property(s, "rotation_degrees:z", randf_range(-120, 120), 0.5)
	t.tween_property(s, "scale", Vector3.ONE * 0.01, 0.5).set_delay(0.15).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.chain().tween_callback(s.queue_free)
