@tool
class_name PaperPart
extends Node3D
## One paper cut-out piece: a finely divided sheet that can bend, curl and
## wrap (see shaders/paper.gdshader), with optional art on its back side.
## The node's origin IS the pivot (shoulder, neck, hip...). Parent parts to
## each other to build a skeleton and rotate them in full 3D.
## back_texture must be the same size as texture, already mirrored to line up
## with the front (tools/slice_character.gd produces them that way).

const SHADER := preload("res://shaders/paper.gdshader")
const LAYER_DEPTH := 0.012
const BIG_AABB := AABB(Vector3(-4, -4, -4), Vector3(8, 8, 8))

@export var texture: Texture2D:
	set(v):
		texture = v
		_rebuild()
@export var back_texture: Texture2D:
	set(v):
		back_texture = v
		_apply()
## Pivot in image pixels, measured from the PNG's top-left corner.
@export var pivot_px := Vector2.ZERO:
	set(v):
		pivot_px = v
		_rebuild()
## Stacking order inside the rig. Higher = in front.
@export var layer := 0.0:
	set(v):
		layer = v
		_apply()
## Metres per pixel. 0.005 means a 200 px tall piece is 1 m tall.
@export var pixel_size := 0.005:
	set(v):
		pixel_size = v
		_rebuild()
@export var tint := Color.WHITE:
	set(v):
		tint = v
		_apply()
## Degrees of in-plane bend along the piece's length.
@export var bend := 0.0:
	set(v):
		bend = v
		_param("bend", deg_to_rad(v))
## Degrees of curl toward (+) / away from (-) the camera along the length.
@export var curl := 0.0:
	set(v):
		curl = v
		_param("curl", deg_to_rad(v))
## Degrees of cylinder roll across the width.
@export var wrap := 0.0:
	set(v):
		wrap = v
		_param("wrap", deg_to_rad(v))

var mesh_instance: MeshInstance3D
var material: ShaderMaterial
var axis := Vector2(0, -1)
var length := 1.0
var width := 1.0


func _ready() -> void:
	_rebuild()


func _ensure() -> void:
	if mesh_instance == null:
		mesh_instance = MeshInstance3D.new()
		mesh_instance.name = "Sheet"
		mesh_instance.custom_aabb = BIG_AABB
		add_child(mesh_instance, false, Node.INTERNAL_MODE_FRONT)
		material = ShaderMaterial.new()
		material.shader = SHADER
		mesh_instance.material_override = material


func _rebuild() -> void:
	_ensure()
	if texture == null:
		mesh_instance.mesh = null
		return
	var w := float(texture.get_width())
	var h := float(texture.get_height())
	var ps := pixel_size
	var cols := clampi(int(w / 28.0), 4, 28)
	var rows := clampi(int(h / 28.0), 4, 28)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in rows + 1:
		for i in cols + 1:
			var u := float(i) / cols
			var v := float(j) / rows
			st.set_uv(Vector2(u, v))
			st.add_vertex(Vector3((u * w - pivot_px.x) * ps, (pivot_px.y - v * h) * ps, 0.0))
	for j in rows:
		for i in cols:
			var a := j * (cols + 1) + i
			var b := a + 1
			var c := a + cols + 1
			var d := c + 1
			st.add_index(a)
			st.add_index(b)
			st.add_index(d)
			st.add_index(a)
			st.add_index(d)
			st.add_index(c)
	mesh_instance.mesh = st.commit()

	# Bend axis: from the pivot toward the middle of the art.
	var lo := Vector2(-pivot_px.x, pivot_px.y - h) * ps
	var hi := Vector2(w - pivot_px.x, pivot_px.y) * ps
	var center := (lo + hi) * 0.5
	axis = center.normalized() if center.length() > 0.01 else Vector2(0, 1)
	var perp := Vector2(-axis.y, axis.x)
	length = 0.05
	var half_w := 0.05
	for corner in [lo, hi, Vector2(lo.x, hi.y), Vector2(hi.x, lo.y)]:
		length = maxf(length, corner.dot(axis))
		half_w = maxf(half_w, absf(corner.dot(perp)))
	width = half_w * 2.0
	_apply()


func _apply() -> void:
	if material == null:
		return
	material.set_shader_parameter("front_tex", texture)
	_front = texture
	material.set_shader_parameter("back_tex", back_texture)
	material.set_shader_parameter("has_back", back_texture != null)
	material.set_shader_parameter("tint", tint)
	material.set_shader_parameter("axis", axis)
	material.set_shader_parameter("length", length)
	material.set_shader_parameter("width", width)
	material.set_shader_parameter("layer_offset", layer * LAYER_DEPTH)
	material.set_shader_parameter("bend", deg_to_rad(bend))
	material.set_shader_parameter("curl", deg_to_rad(curl))
	material.set_shader_parameter("wrap", deg_to_rad(wrap))


func _param(p: String, v: float) -> void:
	if material:
		material.set_shader_parameter(p, v)


## Swap the front art without rebuilding (face swaps share one canvas size).
func set_front_texture(tex: Texture2D) -> void:
	if material and _front != tex:
		_front = tex
		material.set_shader_parameter("front_tex", tex)


var _front: Texture2D


# --- Deformation on the CPU (mirrors paper.gdshader) -------------------------------

static func _arc(s: float, t: float, angle: float, len: float) -> Vector2:
	if absf(angle) < 0.0005:
		return Vector2(s, t)
	var r := len / angle
	var a := s / r
	return Vector2((r - t) * sin(a), r - (r - t) * cos(a))


## Where a point of the flat sheet (local space, pivot at origin) ends up
## after bend / curl / wrap, exactly like the shader does it.
func deform(v: Vector3) -> Vector3:
	var perp := Vector2(-axis.y, axis.x)
	var p2 := Vector2(v.x, v.y)
	var s := p2.dot(axis)
	var t := p2.dot(perp)
	var z := v.z
	var w := _arc(t, -z, deg_to_rad(wrap), width)
	t = w.x
	z = -w.y
	var back_part := minf(s, 0.0)
	var c := _arc(maxf(s, 0.0), z, deg_to_rad(curl), length)
	z = c.y
	var b := _arc(c.x, t, deg_to_rad(bend), length)
	s = b.x + back_part
	t = b.y
	var o := axis * s + perp * t
	return Vector3(o.x, o.y, z)


## A frame at `frac` of the way from the pivot to the tip (1.0 = the tip),
## following the bent sheet: origin on the sheet, -Y pointing along it
## (toward the tip), Z out of the sheet. Local to this part.
func tip_transform(frac := 0.92) -> Transform3D:
	var p := axis * length * frac
	var q := axis * length * maxf(frac - 0.08, 0.0)
	var a := deform(Vector3(p.x, p.y, 0.0))
	var b := deform(Vector3(q.x, q.y, 0.0))
	var down := (a - b).normalized() if a.distance_to(b) > 0.0001 else Vector3(axis.x, axis.y, 0.0)
	var z := Vector3.BACK
	var x := (-down).cross(z).normalized()
	z = x.cross(-down).normalized()
	return Transform3D(Basis(x, -down, z), a)
