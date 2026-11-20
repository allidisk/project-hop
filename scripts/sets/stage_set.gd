class_name StageSet
extends Node3D
## Base for a level's diorama ("set": "library" in level.json loads
## res://scripts/sets/library_set.gd). A set builds its props from
## res://assets/sprites/sets/<id>/<name>.png and reacts to the song.
## Props are sized by world height, so replacement art can be any resolution.
##
## Stage coordinates: teacher stands at x=-1.7, player at x=+1.7 (z=0.4),
## the wide camera sits at z=10.5 looking at the origin. Floor is y=0.

var set_id := ""
var level: Level
## Set by the stage: song beat, 0..1 progress, the rigs.
var beat := 0.0
var progress := 0.0
var teacher: PaperRig
var player: PaperRig


static func make(id: String) -> StageSet:
	var path := "res://scripts/sets/%s_set.gd" % id
	if id.is_empty() or not ResourceLoader.exists(path):
		return null
	var s: StageSet = load(path).new()
	s.set_id = id
	s.name = "Set"
	return s


func dir() -> String:
	return "res://assets/sprites/sets/%s" % set_id


func tex(file: String) -> Texture2D:
	return AssetLoader.texture(dir().path_join(file + ".png"))


## A paper flat standing on `pos`, `height` metres tall. `pivot` is where
## it's pinned, as a fraction of the image (0.5, 1 = bottom centre).
func prop(file: String, height: float, pos: Vector3, pivot := Vector2(0.5, 1.0), parent: Node3D = null) -> PaperPart:
	var t := tex(file)
	if t == null:
		push_warning("Set '%s': missing %s.png" % [set_id, file])
		return null
	var p := PaperPart.new()
	p.name = file.to_pascal_case()
	p.texture = t
	p.pixel_size = height / t.get_height()
	p.pivot_px = pivot * Vector2(t.get_width(), t.get_height())
	p.position = pos
	(parent if parent else self).add_child(p)
	return p


## A soft additive glow disc (lamp light, sparkle haze).
func glow(pos: Vector3, radius: float, col: Color) -> MeshInstance3D:
	var g := GradientTexture2D.new()
	g.fill = GradientTexture2D.FILL_RADIAL
	g.fill_from = Vector2(0.5, 0.5)
	g.fill_to = Vector2(1.0, 0.5)
	var grad := Gradient.new()
	grad.set_color(0, Color(1, 1, 1, 1))
	grad.set_color(1, Color(1, 1, 1, 0))
	g.gradient = grad
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_texture = g
	m.albedo_color = col
	m.no_depth_test = false
	var q := QuadMesh.new()
	q.size = Vector2(radius * 2.0, radius * 2.0)
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.material_override = m
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


# --- overridables ------------------------------------------------------------------------

func background_color() -> Color:
	return Color("9fd3e0")


## Build the diorama (called once, after level/teacher/player are set).
func build() -> void:
	pass


## Every frame while playing (and idling on the title).
func tick(_delta: float) -> void:
	pass


## A note was performed. who = "teacher" | "player"; grade is "" for the teacher.
func on_note(_note: Chart.Note, _who: String, _grade: String) -> void:
	pass


func on_rank(_old_rank: int, _new_rank: int) -> void:
	pass


func on_section(_title: String) -> void:
	pass
