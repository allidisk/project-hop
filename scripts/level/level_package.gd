class_name LevelPackage
extends RefCounted
## .zip level packages: level.json + every asset it references, with paths
## rewritten relative to the zip root. Written by Hop Studio, read by the game.

const FORMAT := 1


## Packs a Studio project (absolute paths) into a zip. Returns "" or an error message.
static func export_zip(project: Dictionary, zip_path: String) -> String:
	var d: Dictionary = project.duplicate(true)
	d["format"] = FORMAT
	var files := {}  # zip-relative path -> source path
	var missing: Array[String] = []

	var pack := func(src: String, rel_no_ext: String) -> String:
		if src.is_empty() or src.begins_with("#"):
			return src
		if not FileAccess.file_exists(src):
			missing.append(src)
			return src
		var rel := "%s.%s" % [rel_no_ext, src.get_extension().to_lower()]
		files[rel] = src
		return rel

	var audio: Dictionary = d.get("audio", {})
	for k: String in audio:
		audio[k] = pack.call(str(audio[k]), "audio/" + k)
	var clips: Dictionary = d.get("clips", {})
	for k: String in clips:
		clips[k] = pack.call(str(clips[k]), "clips/" + k.validate_filename())
	var chars: Dictionary = d.get("characters", {})
	for cid: String in chars:
		var c: Dictionary = chars[cid]
		var portraits: Dictionary = c.get("portraits", {})
		for e: String in portraits:
			portraits[e] = pack.call(str(portraits[e]), "portraits/%s_%s" % [cid.validate_filename(), e.validate_filename()])
		var vc: Variant = c.get("voice", {}).get("clips")
		if vc is Dictionary:
			for v: String in vc:
				vc[v] = pack.call(str(vc[v]), "voices/%s/%s" % [cid.validate_filename(), v])
	var scenes: Dictionary = d.get("cutscenes", {})
	for sid: String in scenes:
		var cs: Dictionary = scenes[sid]
		if cs.has("bg"):
			cs["bg"] = pack.call(str(cs["bg"]), "backgrounds/%s" % sid.validate_filename())
		var steps: Array = cs.get("steps", [])
		for i in steps.size():
			var st: Dictionary = steps[i]
			if st.has("bg"):
				st["bg"] = pack.call(str(st["bg"]), "backgrounds/%s_%d" % [sid.validate_filename(), i])

	if not missing.is_empty():
		return "Missing files:\n" + "\n".join(missing)

	var zp := ZIPPacker.new()
	var err := zp.open(zip_path)
	if err != OK:
		return "Could not write %s (error %d)" % [zip_path, err]
	zp.start_file("level.json")
	zp.write_file(JSON.stringify(d, "\t").to_utf8_buffer())
	zp.close_file()
	for rel: String in files:
		zp.start_file(rel)
		zp.write_file(FileAccess.get_file_as_bytes(files[rel]))
		zp.close_file()
	zp.close()
	return ""


static func read_manifest(zip_path: String) -> Dictionary:
	var zr := ZIPReader.new()
	if zr.open(zip_path) != OK:
		push_error("Could not open %s" % zip_path)
		return {}
	var d: Variant = JSON.parse_string(zr.read_file("level.json").get_string_from_utf8())
	zr.close()
	return d if d is Dictionary else {}


## Extracts every file into dest_dir. Returns "" or an error message.
static func extract_zip(zip_path: String, dest_dir: String) -> String:
	var zr := ZIPReader.new()
	if zr.open(zip_path) != OK:
		return "Could not open %s" % zip_path
	for f: String in zr.get_files():
		if f.ends_with("/") or f.contains("..") or f.begins_with("/"):
			continue
		var out := dest_dir.path_join(f)
		DirAccess.make_dir_recursive_absolute(out.get_base_dir())
		var fa := FileAccess.open(out, FileAccess.WRITE)
		if fa == null:
			zr.close()
			return "Could not write %s" % out
		fa.store_buffer(zr.read_file(f))
		fa.close()
	zr.close()
	return ""
