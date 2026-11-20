extends SceneTree
## Adds the white paper-cut border around every PNG in a character folder.
## Usage: Godot --headless --path . -s res://tools/add_paper_border.gd -- binn [radius=9] [#ffffff]
##
## The untouched files are kept in <folder>/_originals/ (ignored by Godot), and
## the tool always works from those, so running it again (say, with a new
## radius) never stacks borders.


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		print("usage: -- <character folder name> [radius] [color]")
		quit(1)
		return
	var dir := ProjectSettings.globalize_path("res://assets/sprites/characters/%s" % args[0])
	var radius := int(args[1]) if args.size() > 1 else 9
	var paper := Color(args[2]) if args.size() > 2 else Color.WHITE
	var originals := dir.path_join("_originals")
	if not DirAccess.dir_exists_absolute(originals):
		DirAccess.make_dir_recursive_absolute(originals)
		FileAccess.open(originals.path_join(".gdignore"), FileAccess.WRITE).close()
		for f in DirAccess.get_files_at(dir):
			if f.get_extension().to_lower() == "png":
				DirAccess.copy_absolute(dir.path_join(f), originals.path_join(f))
		print("Backed up originals to ", originals)

	var disc: Array[Vector2i] = []
	for dy in range(-radius, radius + 1):
		for dx in range(-radius, radius + 1):
			if dx * dx + dy * dy <= radius * radius + radius:  # slightly round, not diamond
				disc.append(Vector2i(dx, dy))

	var cache := {}  # alpha signature -> border mask, so identical silhouettes are computed once
	var t0 := Time.get_ticks_msec()
	var n := 0
	for f in DirAccess.get_files_at(originals):
		if f.get_extension().to_lower() != "png":
			continue
		var img := Image.load_from_file(originals.path_join(f))
		img.convert(Image.FORMAT_RGBA8)
		var w := img.get_width()
		var h := img.get_height()
		var data := img.get_data()
		var solid := PackedByteArray()
		solid.resize(w * h)
		for i in w * h:
			solid[i] = 1 if data[i * 4 + 3] > 127 else 0
		var key := hash(solid)
		if not cache.has(key):
			var mask := PackedByteArray()
			mask.resize(w * h)
			for y in h:
				for x in w:
					var i := y * w + x
					if solid[i] == 0:
						continue
					# Only edge pixels need stamping.
					if x > 0 and x < w - 1 and y > 0 and y < h - 1 \
							and solid[i - 1] and solid[i + 1] and solid[i - w] and solid[i + w]:
						continue
					for o in disc:
						var px := x + o.x
						var py := y + o.y
						if px >= 0 and py >= 0 and px < w and py < h:
							mask[py * w + px] = 1
			cache[key] = mask
		var border: PackedByteArray = cache[key]
		var clipped := false
		for y in h:
			for x in w:
				var i := y * w + x
				if border[i] == 1 and solid[i] == 0:
					var a := data[i * 4 + 3] / 255.0
					var c := Color(data[i * 4] / 255.0, data[i * 4 + 1] / 255.0, data[i * 4 + 2] / 255.0)
					img.set_pixel(x, y, paper.lerp(c, a))  # art (if any) over paper
					if x == 0 or y == 0 or x == w - 1 or y == h - 1:
						clipped = true
		img.save_png(dir.path_join(f))
		n += 1
		if clipped:
			print("  WARNING: %s — the border touches the canvas edge; give the art more room there." % f)
	print("Bordered %d images (radius %d px) in %.1fs" % [n, radius, (Time.get_ticks_msec() - t0) / 1000.0])
	quit(0)
