class_name RigBuilder
extends RefCounted
## Builds a PaperRig from a sliced character (res://assets/sprites/characters/<id>/rig/rig.json,
## produced by tools/slice_character.gd).

const ROOT := "res://assets/sprites/characters"


static func rig_path(rig_id: String) -> String:
	return ROOT.path_join(rig_id).path_join("rig/rig.json")


static func exists(rig_id: String) -> bool:
	return not rig_id.is_empty() and FileAccess.file_exists(rig_path(rig_id))


static func available() -> Array[String]:
	var out: Array[String] = []
	for d in DirAccess.get_directories_at(ROOT):
		if exists(d):
			out.append(d)
	return out


static func build(rig_id: String, node_name := "") -> PaperRig:
	var path := rig_path(rig_id)
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not d is Dictionary:
		push_error("Bad rig file: %s" % path)
		return null
	var base := path.get_base_dir()
	var ps := float(d.get("pixel_size", 0.0025))

	var rig := PaperRig.new()
	rig.name = node_name if not node_name.is_empty() else rig_id
	var vis := Node3D.new()
	vis.name = "Visual"
	rig.add_child(vis)
	rig.visual = vis
	rig.front_facing = str(d.get("facing", "side")) == "front"

	# Create parts parents-first.
	var defs: Dictionary = d.get("parts", {})
	var nodes := {}
	var pending: Array = defs.keys()
	var guard := 0
	while not pending.is_empty() and guard < 100:
		guard += 1
		for pname: String in pending.duplicate():
			var pd: Dictionary = defs[pname]
			var parent_name := str(pd.get("parent", ""))
			if not parent_name.is_empty() and not nodes.has(parent_name):
				continue
			var p := PaperPart.new()
			p.name = pname
			p.pixel_size = ps
			p.layer = float(pd.get("layer", 0))
			p.pivot_px = Vector2(pd.pivot[0], pd.pivot[1])
			p.texture = AssetLoader.texture(base.path_join(str(pd.texture)))
			if pd.has("back"):
				p.back_texture = AssetLoader.texture(base.path_join(str(pd.back)))
			p.position = Vector3(float(pd.pos[0]) * ps, -float(pd.pos[1]) * ps, 0.0)
			PaperRig.apply_rest(p, pd.get("rest", 0.0))
			var parent: Node3D = vis if parent_name.is_empty() else nodes[parent_name]
			parent.add_child(p)
			nodes[pname] = p
			pending.erase(pname)

	rig.poses = d.get("poses", {})
	var faces: Dictionary = d.get("faces", {})
	for fname: String in faces:
		var t := AssetLoader.texture(base.path_join(str(faces[fname])))
		if t:
			rig.faces[fname] = t
	var fp := str(d.get("face_part", ""))
	if nodes.has(fp):
		rig.face_part = nodes[fp]
	rig.set_mood(str(d.get("default_face", "neutral")))
	return rig
