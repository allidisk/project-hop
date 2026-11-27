class_name Portrait
extends Control
## A character portrait in a cutscene. Slides in/out, dims when not
## speaking, and does a little paper wobble on each spoken syllable.

const SIZE := Vector2(640, 780)
const DIM := Color(0.72, 0.7, 0.68)

var char_id := ""
var side := "left"
var textures := {}  ## emotion -> Texture2D
var art: TextureRect
var on_stage := false

var _talk_tween: Tween
var _state_tween: Tween


func setup(id: String, tex: Dictionary, on_side: String, flip_on_right := true) -> void:
	char_id = id
	textures = tex
	side = on_side
	size = SIZE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	art = TextureRect.new()
	art.size = SIZE
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.pivot_offset = Vector2(SIZE.x * 0.5, SIZE.y)  # wobble from the bottom, like a puppet on a stick
	art.flip_h = side == "right" and flip_on_right
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(art)
	if not rig:
		set_emotion("neutral")
	position = _offscreen_pos()
	visible = false


func _home_pos() -> Vector2:
	return Vector2(60, 300) if side == "left" else Vector2(1920 - 60 - SIZE.x, 300)


func _offscreen_pos() -> Vector2:
	return _home_pos() + Vector2(-760 if side == "left" else 760, 0)


func set_emotion(emotion: String) -> void:
	if rig:
		_rig_emotion(emotion)
		return
	art.texture = textures.get(emotion, textures.get("neutral"))


# --- Live rig portraits ------------------------------------------------------------
# When a character has a sliced rig but no drawn portraits, the portrait is a
# small 3D view of the rig itself (chest up): it idles, blinks, changes face
# with the emotion and lip-syncs each voice blip.

## Emotion -> [face, pose]. A face may be "first|fallback"; anything the rig
## lacks falls back to "neutral".
const RIG_EMOTIONS := {
	"neutral": ["neutral", ""],
	"happy": ["e", "north"],
	"surprised": ["startled|o", "north"],
	"sad": ["frown", "miss"],
	"sleepy": ["neutral_blink", "miss"],
	"angry": ["frown", "south"],
}

var rig: PaperRig
var _vp: SubViewport


func setup_rig(id: String, rig_id: String, on_side: String) -> void:
	_vp = SubViewport.new()
	_vp.size = Vector2i(SIZE)
	_vp.transparent_bg = true
	_vp.own_world_3d = true
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_vp)
	rig = RigBuilder.build(rig_id, "PortraitRig")
	rig.energy = 0.35
	_vp.add_child(rig)
	var cam := Camera3D.new()
	_vp.add_child(cam)
	# Frame the head and shoulders, whatever the rig's size (the rig isn't in
	# the tree yet, so walk its transforms by hand).
	var head := rig.find_child("head", true, false) as Node3D
	var head_pos := Vector3(0, 2.0, 0)
	if head:
		var xf := Transform3D.IDENTITY
		var n: Node = head
		while n and n != rig:
			if n is Node3D:
				xf = (n as Node3D).transform * xf
			n = n.get_parent()
		head_pos = xf.origin
	# top = the head art's top edge (hair, hats, lids...), bottom = the shoulders
	var above := 1.0
	if head is PaperPart and (head as PaperPart).texture:
		var hp := head as PaperPart
		above = hp.pivot_px.y * hp.pixel_size
	var top := head_pos.y + above + 0.12
	var bottom := head_pos.y - above * 0.75
	cam.fov = 34.0
	var dist := (top - bottom) / (2.0 * tan(deg_to_rad(cam.fov * 0.5)))
	var look := Vector3(head_pos.x, (top + bottom) * 0.5, head_pos.z)
	cam.look_at_from_position(look + Vector3(0, 0, dist), look)
	setup(id, {}, on_side, false)
	art.texture = _vp.get_texture()


func _rig_emotion(emotion: String) -> void:
	var e: Array = RIG_EMOTIONS.get(emotion, RIG_EMOTIONS.neutral)
	var face := "neutral"
	for f: String in str(e[0]).split("|"):
		if rig.faces.has(f):
			face = f
			break
	rig.set_mood(face)
	if not str(e[1]).is_empty():
		rig.pose(e[1])


## Lip-sync one voice blip.
func say_vowel(v: String) -> void:
	if rig and not v.is_empty():
		rig.sing(0.11, v)


func enter() -> void:
	if on_stage:
		return
	on_stage = true
	visible = true
	position = _offscreen_pos()
	art.rotation_degrees = -8.0 if side == "left" else 8.0
	_retween()
	_state_tween.tween_property(self, "position", _home_pos(), 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_state_tween.tween_property(art, "rotation_degrees", 0.0, 0.45).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


func exit() -> void:
	if not on_stage:
		return
	on_stage = false
	_retween()
	_state_tween.tween_property(self, "position", _offscreen_pos(), 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	_state_tween.chain().tween_callback(hide)


func set_active(active: bool) -> void:
	var t := create_tween().set_parallel(true)
	t.tween_property(art, "modulate", Color.WHITE if active else DIM, 0.15)
	t.tween_property(art, "scale", Vector2.ONE if active else Vector2(0.94, 0.94), 0.15)
	if active:
		move_to_front()


## One syllable: squash + random tilt, springing back.
func talk() -> void:
	if _talk_tween:
		_talk_tween.kill()
	art.scale = Vector2(1.025, 0.965)
	art.rotation_degrees = randf_range(-1.6, 1.6)
	_talk_tween = create_tween().set_parallel(true)
	_talk_tween.tween_property(art, "scale", Vector2.ONE, 0.09)
	_talk_tween.tween_property(art, "rotation_degrees", 0.0, 0.12)


## A bigger hop, for emotion changes.
func pop() -> void:
	var t := create_tween()
	t.tween_property(art, "position:y", -40.0, 0.08).set_ease(Tween.EASE_OUT)
	t.tween_property(art, "position:y", 0.0, 0.18).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)


func _retween() -> void:
	if _state_tween:
		_state_tween.kill()
	_state_tween = create_tween().set_parallel(true)
