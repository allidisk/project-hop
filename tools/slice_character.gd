extends SceneTree
## Slices a full-body drawing (T-pose, front + optional back view) into
## paper-puppet parts, seals every cut with an ink line + paper border, and
## writes <character>/rig/rig.json plus one PNG per part (and per face).
##
## Usage: Godot --headless --path . -s res://tools/slice_character.gd -- hop
## Input:  res://assets/sprites/characters/<id>/rig_source.json
##
## How cutting works: each "cut" is a polyline drawn across the drawing where
## two parts meet. Parts are then flood-filled from their "seed" points, so
## every cut must fully separate its two sides (the tool reports leaks).

var W := 0
var H := 0
var cfg: Dictionary
var ink_color: Color
var paper_color: Color


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var id := args[0] if args.size() > 0 else "hop"
	var dir := "res://assets/sprites/characters/%s" % id
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(dir.path_join("rig_source.json")))
	if not parsed is Dictionary:
		print("ERROR: missing or invalid %s/rig_source.json" % dir)
		quit(1)
		return
	cfg = parsed
	ink_color = Color(str(cfg.get("ink_color", "#000000")))
	paper_color = Color(str(cfg.get("paper_color", "#ffffff")))
	var out_dir := dir.path_join("rig")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir))

	var t0 := Time.get_ticks_msec()
	var front_view: Dictionary = cfg.front
	var front := _slice(_load(dir, str(front_view.image)), front_view)
	if front.is_empty():
		quit(1)
		return
	var front_parts: Dictionary = front_view.parts

	# Face variants: same head mask, colours from each face image.
	var face_imgs := {}
	var face_part := str(cfg.get("face_part", ""))
	if not face_part.is_empty() and cfg.has("faces"):
		for fname: String in cfg.faces:
			var fimg := _load(dir, str(cfg.faces[fname]))
			if fimg != null:
				face_imgs[fname] = _compose(front, front.names.find(face_part) + 1, fimg).image

	# Back view: the reverse side of each sheet.
	var back := {}
	var back_view: Dictionary = cfg.get("back", {})
	if not back_view.is_empty():
		back = _slice(_load(dir, str(back_view.image)), back_view)
		if back.is_empty():
			quit(1)
			return

	var out_parts := {}
	var faces := {}
	for pname: String in front_parts:
		var pd: Dictionary = front_parts[pname]
		var res: Dictionary = front.results[pname]
		var fimg: Image = res.image
		var offset: Vector2 = res.offset
		var pivot := Vector2(pd.pivot[0], pd.pivot[1])
		var fpiv := pivot - offset  # pivot inside the cropped front image
		# Canvas = union of front and (mirrored) back art, both pivot-aligned.
		var canvas := Rect2(-fpiv, Vector2(fimg.get_size()))
		var bimg: Image = null
		var bpiv := Vector2.ZERO
		if not back.is_empty() and back_view.parts.has(pname):
			var bres: Dictionary = back.results[pname]
			bimg = (bres.image as Image).duplicate()
			bimg.flip_x()
			var bp: Array = back_view.parts[pname].pivot
			var raw := Vector2(bp[0], bp[1]) - (bres.offset as Vector2)
			bpiv = Vector2(bimg.get_width() - raw.x, raw.y)
			canvas = canvas.merge(Rect2(-bpiv, Vector2(bimg.get_size())))
		var size := Vector2i(ceili(canvas.size.x), ceili(canvas.size.y))
		var cpiv := -canvas.position
		var place := func(img: Image, piv: Vector2) -> Image:
			var out := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
			out.fill(Color(0, 0, 0, 0))
			out.blit_rect(img, Rect2i(Vector2i.ZERO, img.get_size()), Vector2i(roundi(cpiv.x - piv.x), roundi(cpiv.y - piv.y)))
			return out

		var file := "%s.png" % pname
		(place.call(fimg, fpiv) as Image).save_png(ProjectSettings.globalize_path(out_dir.path_join(file)))
		var parent := str(pd.get("parent", ""))
		var origin := Vector2(front_view.ground[0], front_view.ground[1])
		if not parent.is_empty():
			origin = Vector2(front_parts[parent].pivot[0], front_parts[parent].pivot[1])
		out_parts[pname] = {
			"texture": file,
			"pivot": [cpiv.x, cpiv.y],
			"parent": parent,
			"pos": [pivot.x - origin.x, pivot.y - origin.y],
			"layer": int(pd.get("layer", 0)),
			"rest": pd.get("rest", 0.0),
		}
		if bimg != null:
			var bfile := "back_%s.png" % pname
			(place.call(bimg, bpiv) as Image).save_png(ProjectSettings.globalize_path(out_dir.path_join(bfile)))
			out_parts[pname]["back"] = bfile
		if pname == face_part:
			for fname: String in face_imgs:
				var ffile := "%s_%s.png" % [face_part, fname]
				(place.call(face_imgs[fname], fpiv) as Image).save_png(ProjectSettings.globalize_path(out_dir.path_join(ffile)))
				faces[fname] = ffile
	var rig := {
		"pixel_size": float(cfg.get("pixel_size", 0.0025)),
		"facing": str(cfg.get("facing", "side")),
		"parts": out_parts,
		"face_part": face_part,
		"default_face": str(cfg.get("default_face", "neutral")),
		"faces": faces,
		"poses": cfg.get("poses", {}),
	}
	var f := FileAccess.open(out_dir.path_join("rig.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify(rig, "\t"))
	f.close()
	print("Rig written to %s in %.1fs (%d parts, %d faces)" % [out_dir, (Time.get_ticks_msec() - t0) / 1000.0, out_parts.size(), faces.size()])
	quit(0)


func _load(dir: String, file: String) -> Image:
	var img := Image.load_from_file(ProjectSettings.globalize_path(dir.path_join(file)))
	if img == null:
		print("ERROR: could not load ", file)
		return null
	img.convert(Image.FORMAT_RGBA8)
	return img


# --- Slicing ------------------------------------------------------------------

## Returns {names, label, seam masks..., results: {part: {image, offset}}}
func _slice(img: Image, view: Dictionary) -> Dictionary:
	if img == null:
		return {}
	W = img.get_width()
	H = img.get_height()
	var n := W * H
	var data := img.get_data()
	var label := PackedInt32Array()
	label.resize(n)
	for i in n:
		label[i] = 0 if data[i * 4 + 3] > 127 else -1

	var cut := PackedByteArray()
	cut.resize(n)
	for line: Array in view.cuts:
		for k in line.size() - 1:
			_raster(cut, Vector2(line[k][0], line[k][1]), Vector2(line[k + 1][0], line[k + 1][1]))

	var names: Array = view.parts.keys()
	var ok := true
	for pi in names.size():
		var seed: Array = view.parts[names[pi]].seed
		var s := int(seed[1]) * W + int(seed[0])
		if label[s] != 0 or cut[s] != 0:
			var other: String = names[label[s] - 1] if label[s] > 0 else ("a cut line" if cut[s] else "transparent area")
			print("ERROR: seed of '%s' at %s is inside %s — a cut doesn't fully separate the parts." % [names[pi], seed, other])
			ok = false
			continue
		_fill(label, cut, s, pi + 1)
	_save_debug(img, label, cut, str(view.get("image", "view")))
	if not ok:
		return {}

	# Hand cut-line pixels and any stray islands to the nearest part.
	var loose := PackedInt32Array()
	for i in n:
		if label[i] == 0:
			loose.append(i)
	var changed := true
	while changed and loose.size() > 0:
		changed = false
		var still := PackedInt32Array()
		var assign := {}
		for p in loose:
			var l := _neighbor_label(label, p)
			if l > 0:
				assign[p] = l
			else:
				still.append(p)
		for p: int in assign:
			label[p] = assign[p]
			changed = true
		loose = still

	var counts := {}
	for i in n:
		if label[i] > 0:
			counts[names[label[i] - 1]] = counts.get(names[label[i] - 1], 0) + 1
	print("  %s parts: %s" % [str(view.get("image", "")), counts])

	var sliced := {"names": names, "label": label}
	var results := {}
	for pi in names.size():
		results[names[pi]] = _compose(sliced, pi + 1, img)
	sliced["results"] = results
	return sliced


## Writes a picture of the fill (one tint per part, cuts in red) for checking cut lines.
func _save_debug(img: Image, label: PackedInt32Array, cut: PackedByteArray, tag: String) -> void:
	var tints := [Color.GRAY, Color.RED, Color.ORANGE, Color.YELLOW, Color.GREEN, Color.CYAN, Color.BLUE, Color.MAGENTA, Color.PURPLE]
	var dbg := Image.create(W, H, false, Image.FORMAT_RGB8)
	for y in H:
		for x in W:
			var p := y * W + x
			var c := img.get_pixel(x, y)
			var base := Color(0.15, 0.15, 0.15).lerp(Color(c.r, c.g, c.b), c.a)
			if cut[p] != 0:
				base = Color.RED
			elif label[p] > 0:
				base = base.lerp(tints[label[p] % tints.size()], 0.45)
			dbg.set_pixel(x, y, base)
	var path := ProjectSettings.globalize_path("user://slice_debug_%s.png" % tag.get_basename())
	dbg.save_png(path)
	print("  debug image: ", path)


func _fill(label: PackedInt32Array, cut: PackedByteArray, start: int, l: int) -> void:
	var stack := PackedInt32Array([start])
	label[start] = l
	while stack.size() > 0:
		var p := stack[stack.size() - 1]
		stack.resize(stack.size() - 1)
		var x := p % W
		if x > 0 and label[p - 1] == 0 and cut[p - 1] == 0:
			label[p - 1] = l
			stack.append(p - 1)
		if x < W - 1 and label[p + 1] == 0 and cut[p + 1] == 0:
			label[p + 1] = l
			stack.append(p + 1)
		if p >= W and label[p - W] == 0 and cut[p - W] == 0:
			label[p - W] = l
			stack.append(p - W)
		if p < W * (H - 1) and label[p + W] == 0 and cut[p + W] == 0:
			label[p + W] = l
			stack.append(p + W)


func _neighbor_label(label: PackedInt32Array, p: int) -> int:
	var x := p % W
	if x > 0 and label[p - 1] > 0:
		return label[p - 1]
	if x < W - 1 and label[p + 1] > 0:
		return label[p + 1]
	if p >= W and label[p - W] > 0:
		return label[p - W]
	if p < W * (H - 1) and label[p + W] > 0:
		return label[p + W]
	return 0


func _raster(cut: PackedByteArray, a: Vector2, b: Vector2) -> void:
	var steps := int(a.distance_to(b) * 3.0) + 1
	for s in steps + 1:
		var q := a.lerp(b, float(s) / steps)
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				var x := int(roundf(q.x)) + dx
				var y := int(roundf(q.y)) + dy
				if x >= 0 and y >= 0 and x < W and y < H:
					cut[y * W + x] = 1


func _is_soft(a: String, b: String) -> bool:
	for pair: Array in cfg.get("soft_seams", []):
		if (pair[0] == a and pair[1] == b) or (pair[0] == b and pair[1] == a):
			return true
	return false


## Build one part's image: its own pixels, ink sealing along cuts to other
## parts, and a paper border (or copied art, for soft seams) past the cut.
func _compose(sliced: Dictionary, l: int, src: Image) -> Dictionary:
	var label: PackedInt32Array = sliced.label
	var names: Array = sliced.names
	var me: String = names[l - 1]
	var ink_w := int(cfg.get("ink", 10))
	var border_w := int(cfg.get("border", 7))
	var soft_w := int(cfg.get("soft", 14))

	# Seam pixels: mine, touching another part.
	var seal_seeds := PackedInt32Array()
	var out_seal := PackedInt32Array()
	var out_soft := PackedInt32Array()
	var minx := W
	var miny := H
	var maxx := -1
	var maxy := -1
	for p in label.size():
		if label[p] != l:
			continue
		var x := p % W
		var y := p / W
		minx = mini(minx, x)
		maxx = maxi(maxx, x)
		miny = mini(miny, y)
		maxy = maxi(maxy, y)
		for q in [p - 1 if x > 0 else -1, p + 1 if x < W - 1 else -1, p - W if y > 0 else -1, p + W if y < H - 1 else -1]:
			if q >= 0 and label[q] > 0 and label[q] != l:
				if _is_soft(me, names[label[q] - 1]):
					out_soft.append(q)
				else:
					seal_seeds.append(p)
					out_seal.append(q)

	var ink := _grow(label, seal_seeds, ink_w, func(lab: int) -> bool: return lab == l)
	var paper := _grow(label, out_seal, border_w, func(lab: int) -> bool: return lab > 0 and lab != l)
	var soft := _grow(label, out_soft, soft_w, func(lab: int) -> bool: return lab > 0 and lab != l)
	for d: Dictionary in [paper, soft]:
		for p: int in d:
			minx = mini(minx, p % W)
			maxx = maxi(maxx, p % W)
			miny = mini(miny, p / W)
			maxy = maxi(maxy, p / W)

	var pad := 2
	var ox := maxi(0, minx - pad)
	var oy := maxi(0, miny - pad)
	var w := mini(W, maxx + pad + 1) - ox
	var h := mini(H, maxy + pad + 1) - oy
	var out := Image.create(w, h, false, Image.FORMAT_RGBA8)
	out.fill(Color(0, 0, 0, 0))
	for y in range(oy, oy + h):
		for x in range(ox, ox + w):
			var p := y * W + x
			if label[p] == l:
				out.set_pixel(x - ox, y - oy, ink_color if ink.has(p) else src.get_pixel(x, y))
			elif soft.has(p):
				out.set_pixel(x - ox, y - oy, src.get_pixel(x, y))
			elif paper.has(p):
				out.set_pixel(x - ox, y - oy, paper_color)
	return {"image": out, "offset": Vector2(ox, oy)}


## BFS (8-neighbour) from seeds through pixels whose label passes `allow`, up to `dist` steps.
func _grow(label: PackedInt32Array, seeds: PackedInt32Array, dist: int, allow: Callable) -> Dictionary:
	var seen := {}
	var frontier := PackedInt32Array()
	for s in seeds:
		if not seen.has(s):
			seen[s] = true
			frontier.append(s)
	for _step in dist - 1:
		var next := PackedInt32Array()
		for p in frontier:
			var x := p % W
			var y := p / W
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					var nx := x + dx
					var ny := y + dy
					if nx < 0 or ny < 0 or nx >= W or ny >= H:
						continue
					var q := ny * W + nx
					if not seen.has(q) and allow.call(label[q]):
						seen[q] = true
						next.append(q)
		frontier = next
	return seen
