class_name PaperRig
extends Node3D
## A paper-doll character: PaperParts under a child node named "Visual",
## animated in full 3D. Every channel (rotation XYZ, bend, curl, wrap) is a
## spring chasing a target = rest + beat groove + current pose, so moves
## overshoot and settle like floppy paper instead of snapping.
##
## Pose spec per part: a number (in-plane degrees) or
##   {"rot": [pitch, yaw, roll], "bend": deg, "curl": deg, "wrap": deg, "scale": [across, along]}
## The special key "puppet" turns/leans the whole doll.
## On top of that: per-part squash & stretch, a whole-body jelly spring that
## squashes on every beat and stretches on every hit, and little hops.
## For rigs with face art it also blinks, holds moods and lip-syncs.

@export var bob_height := 0.07
@export var stiffness := 300.0
@export var damping := 12.0        ## lower = wobblier overshoot
@export var pose_hold := 0.26
@export var pose_gain := 1.35      ## exaggerates every pose
@export var groove_gain := 1.0
@export var hop_speed := 2.6       ## m/s upward kick on a hit
@export var gravity := 22.0
@export var jelly_stiffness := 380.0
@export var jelly_damping := 9.0
@export var beat_squash := 3.2     ## jelly kick on each beat landing
@export var hit_stretch := 5.5     ## jelly kick on each pose hit

var visual: Node3D
var parts: Dictionary = {}
var rest: Dictionary = {}   # part -> {"rot": Vector3, "bcw": Vector3(bend, curl, wrap)}
var poses: Dictionary = {}
## How hard the idle groove dances (0 = still, 1 = normal, 1.5 = hyped).
var energy := 0.6
## Whole-body turn in degrees (e.g. toward the other character).
var look_yaw := 0.0
## Yaw (degrees) that faces the camera, and how far the whole doll may turn
## away from it, so the paper never goes edge-on (stage keeps face_yaw updated).
var face_yaw := 0.0
var max_turn := 35.0

## Front-facing art (drawn toward the camera) never mirrors; it spins instead.
var front_facing := false
## Face art: name -> Texture2D ("neutral", "neutral_blink", "a", "a_blink", ...).
var faces: Dictionary = {}
var face_part: PaperPart
var mood := "neutral"

var _state := {}      # part -> {"rot", "vrot", "bcw", "vbcw"} (all Vector3)
var _body := {"rot": Vector3.ZERO, "vrot": Vector3.ZERO}
var _pose: Dictionary = {}
var _pose_left := 0.0
var _beat := 0.0
var _beat_driven := false
var _spin := 0.0
var _facing := 1.0
var _bubble: Label3D
var _bubble_tween: Tween
var _blink_in := 2.5
var _blink_left := 0.0
var _mouth_plan: Array = []
var _mouth_t := 0.0
var _mood_hold := 0.0
var _base_mood := "neutral"
var _jelly := 0.0     # >0 stretched tall, <0 squashed flat
var _jelly_v := 0.0
var _hop_y := 0.0
var _hop_v := 0.0
var _last_whole_beat := 0
var _act_flip := {}

## Which arm holds tools.
var tool_hand := "arm_r"
var _tool_part: PaperPart
var _tool_name := ""
var _tool_info := {}
var _tool_left := 0.0
var _tool_pop := 0.0
var _tool_bottom := 0.0  # art pixel row of the tool's lowest opaque point


func _ready() -> void:
	if visual == null:
		visual = get_node("Visual")
	_collect(visual)
	_bubble = Label3D.new()
	_bubble.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_bubble.font_size = 72
	_bubble.outline_size = 18
	_bubble.modulate = Color.WHITE
	_bubble.outline_modulate = Color("2b1d14")
	_bubble.position = Vector3(0, 2.6, 0.3)
	_bubble.no_depth_test = true
	_bubble.modulate.a = 0.0
	_bubble.outline_modulate.a = 0.0
	_bubble.hide()
	add_child(_bubble)
	_blink_in = randf_range(1.0, 3.5)


func _collect(n: Node) -> void:
	for c in n.get_children():
		if c is PaperPart:
			var p := c as PaperPart
			rest[p.name] = {"rot": p.rotation_degrees, "bcw": Vector3(p.bend, p.curl, p.wrap)}
			_state[p.name] = {"rot": p.rotation_degrees, "vrot": Vector3.ZERO,
				"bcw": Vector3(p.bend, p.curl, p.wrap), "vbcw": Vector3.ZERO,
				"scl": Vector3.ZERO, "vscl": Vector3.ZERO}
			parts[p.name] = p
		_collect(c)


static func spec(v: Variant) -> Dictionary:
	if v is float or v is int:
		return {"rot": Vector3(0, 0, float(v)), "bcw": Vector3.ZERO, "scl": Vector3.ZERO}
	var d: Dictionary = v if v is Dictionary else {}
	var r: Array = d.get("rot", [0, 0, 0])
	var sc: Array = d.get("scale", [1, 1])
	return {"rot": Vector3(r[0], r[1], r[2]),
		"bcw": Vector3(float(d.get("bend", 0)), float(d.get("curl", 0)), float(d.get("wrap", 0))),
		"scl": Vector3(float(sc[0]) - 1.0, float(sc[1]) - 1.0, 0.0)}


## Set the rest pose of a part from a spec (used by builders).
static func apply_rest(p: PaperPart, v: Variant) -> void:
	var s := spec(v)
	p.rotation_degrees = s.rot
	p.bend = s.bcw.x
	p.curl = s.bcw.y
	p.wrap = s.bcw.z


## Feed the conductor's beat every frame; without it the rig grooves at 100 BPM.
func set_beat(b: float) -> void:
	_beat = b
	_beat_driven = true


func face(dir: float, instant := false) -> void:
	if front_facing:
		return
	if instant:
		_facing = dir
		return
	create_tween().tween_property(self, "_facing", dir, 0.22) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


## Spin the paper doll to show its back (true) or front (false).
func turn_around(show_back: bool, time := 0.35) -> void:
	create_tween().tween_property(self, "_spin", 180.0 if show_back else 0.0, time) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## A full 360° paper spin.
func spin(time := 0.5) -> void:
	_spin = 0.0
	var t := create_tween()
	t.tween_property(self, "_spin", 360.0, time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	t.tween_callback(func() -> void: _spin = 0.0)


func pose(pose_name: String) -> void:
	if not poses.has(pose_name):
		return
	pose_dict(poses[pose_name])


## Do a named move (Actions.ACTIONS): alternates its two poses on repeated
## calls and puts its tool in hand.
func act(act_name: String) -> bool:
	if not Actions.ACTIONS.has(act_name):
		return false
	var a: Dictionary = Actions.ACTIONS[act_name]
	var i := 1 if _act_flip.get(act_name, false) else 0
	_act_flip[act_name] = i == 0
	var key := "%s_%s" % [act_name, "a" if i == 0 else "b"]
	pose_dict(poses[key] if poses.has(key) else _alias(a.poses[i]))
	if not str(a.tool).is_empty():
		hold(a.tool)
	elif _tool_part:
		_tool_left = maxf(_tool_left, 1.0)
	return true


## Generic poses name the torso "torso"; placeholder rigs call it "body".
func _alias(d: Dictionary) -> Dictionary:
	if parts.has("torso") or not parts.has("body") or not d.has("torso"):
		return d
	var out := d.duplicate()
	out["body"] = out["torso"]
	out.erase("torso")
	return out


func pose_dict(p: Dictionary) -> void:
	_pose = p
	_pose_left = pose_hold
	# A kick toward the pose makes hits read instantly (and overshoot).
	for pn: String in _pose:
		if _state.has(pn):
			var s := spec(_pose[pn])
			_state[pn].vrot += s.rot * 10.0 * pose_gain
			_state[pn].vbcw += s.bcw * 10.0 * pose_gain
			_state[pn].vscl += s.scl * 14.0
	# Pop up and stretch; the landing squashes on its own.
	_hop_v = maxf(_hop_v, hop_speed * (0.6 + 0.4 * energy))
	_jelly_v += hit_stretch
	if _state.has("head"):
		_state["head"].vscl += Vector3(-0.8, 1.6, 0.0)  # head stretches up with a lag


func say(text: String) -> void:
	if text.is_empty():
		return
	_bubble.text = text
	if _bubble_tween:
		_bubble_tween.kill()
	_bubble.modulate.a = 1.0
	_bubble.outline_modulate.a = 1.0
	_bubble.show()
	_bubble.scale = Vector3.ONE * 1.3
	_bubble_tween = create_tween().set_parallel(true)
	_bubble_tween.tween_property(_bubble, "scale", Vector3.ONE, 0.12)
	_bubble_tween.tween_property(_bubble, "modulate:a", 0.0, 0.35).set_delay(0.3)
	# the outline has its own colour, so it must fade too (or it lingers as a black word)
	_bubble_tween.tween_property(_bubble, "outline_modulate:a", 0.0, 0.35).set_delay(0.3)
	_bubble_tween.chain().tween_callback(_bubble.hide)


# --- Groove ---------------------------------------------------------------------------

## Idle dance layered on the rest pose, by part role: [rot, bend/curl/wrap, scale].
## `inward` is +1 for left limbs and -1 for right limbs so in-plane bends mirror.
func _groove(pname: String, ph: float, hit: float) -> Array:
	var sway := sin(ph)
	var bounce := sin(ph * 2.0)  # once per beat
	var inward := 1.0 if pname.ends_with("_l") else (-1.0 if pname.ends_with("_r") else 0.0)
	var role := pname.trim_suffix("_l").trim_suffix("_r")
	match role:
		"torso", "body":
			var sq := -hit * 0.16 + (1.0 - hit) * 0.04  # squash on the beat, stretch between
			return [Vector3(-hit * 10.0, sway * 20.0, sway * 7.0),
				Vector3(sway * 18.0, -hit * 26.0 + bounce * 6.0, sway * 6.0),
				Vector3(-sq * 0.8, sq, 0.0)]
		"head":
			var st := hit * 0.10  # head stretches as the body squashes (lagging bobble)
			return [Vector3(hit * 16.0 - 4.0, -sway * 16.0, -sway * 11.0),
				Vector3(0.0, 0.0, sway * 8.0),
				Vector3(-st * 0.7, st, 0.0)]
		"arm":
			return [Vector3(sway * 30.0 * inward - hit * 10.0, sway * inward * 12.0, sway * 10.0 + inward * hit * 8.0),
				Vector3(inward * (16.0 + hit * 30.0), 16.0 + sway * inward * 24.0, 0.0),
				Vector3(0.0, sway * inward * 0.08 + hit * 0.06, 0.0)]
		"lid":  # flip-top lids clap shut on the beat and flutter between
			return [Vector3(0.0, sway * 6.0, -hit * 30.0 + 8.0 + bounce * 6.0),
				Vector3(0.0, sway * 12.0 - hit * 10.0, 0.0),
				Vector3(0.0, hit * 0.08, 0.0)]
		"leg":
			var knee := maxf(0.0, sway * inward) * 30.0 + hit * 12.0
			return [Vector3(-knee * 0.3, 0.0, sway * 5.0 - inward * hit * 4.0),
				Vector3(-inward * knee * 0.8, knee, 0.0),
				Vector3(hit * 0.06, -hit * 0.12, 0.0)]
	return [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]


func _spring(st: Dictionary, key: String, vkey: String, target: Vector3, dt: float, k := -1.0, c := -1.0) -> Vector3:
	var kk := stiffness if k < 0.0 else k
	var cc := damping if c < 0.0 else c
	var x: Vector3 = st[key]
	var v: Vector3 = st[vkey]
	v += (kk * (target - x) - cc * v) * dt
	x += v * dt
	st[key] = x
	st[vkey] = v
	return x


func _process(delta: float) -> void:
	var dt := minf(delta, 1.0 / 30.0)
	if not _beat_driven:
		_beat = Time.get_ticks_msec() / 1000.0 * 100.0 / 60.0
	var ph := _beat * PI
	var frac := _beat - floorf(_beat)
	var hit := pow(1.0 - frac, 3.0)
	var posing := _pose_left > 0.0
	_pose_left -= delta
	var e := energy * groove_gain

	# Beat landing: squash the whole doll (harder when hyped).
	var whole := floori(_beat)
	if whole != _last_whole_beat:
		_last_whole_beat = whole
		_jelly_v -= beat_squash * e

	for pn: String in parts:
		var g := _groove(pn, ph, hit)
		var r: Dictionary = rest[pn]
		var target_rot: Vector3 = r.rot + (g[0] as Vector3) * e
		var target_bcw: Vector3 = r.bcw + (g[1] as Vector3) * e
		var target_scl: Vector3 = (g[2] as Vector3) * e
		if posing and _pose.has(pn):
			var s := spec(_pose[pn])
			target_rot += s.rot * pose_gain
			target_bcw += s.bcw * pose_gain
			target_scl += s.scl
		var st: Dictionary = _state[pn]
		var rot := _spring(st, "rot", "vrot", target_rot, dt)
		var bcw := _spring(st, "bcw", "vbcw", target_bcw, dt)
		var scl := _spring(st, "scl", "vscl", target_scl, dt, 420.0, 11.0)
		var p: PaperPart = parts[pn]
		p.rotation_degrees = rot
		p.bend = bcw.x
		p.curl = bcw.y
		p.wrap = bcw.z
		# scale = [across, along] the sheet's own length axis
		var across := maxf(0.3, 1.0 + scl.x)
		var along := maxf(0.3, 1.0 + scl.y)
		p.scale = Vector3(along, across, 1.0) if absf(p.axis.x) > absf(p.axis.y) else Vector3(across, along, 1.0)

	var body_target := Vector3(hit * 5.0 * e, look_yaw + sin(ph * 0.5) * 10.0 * e, sin(ph) * 5.0 * e)
	if posing and _pose.has("puppet"):
		body_target += spec(_pose["puppet"]).rot * pose_gain
	body_target.y = clampf(body_target.y, face_yaw - max_turn, face_yaw + max_turn)
	var body_rot := _spring(_body, "rot", "vrot", body_target, dt)
	visual.rotation_degrees = body_rot + Vector3(0.0, _spin, 0.0)

	# Hop (ballistic) and whole-body jelly squash/stretch.
	_hop_v -= gravity * dt
	_hop_y += _hop_v * dt
	if _hop_y <= 0.0:
		if _hop_v < -1.0:
			_jelly_v += _hop_v * 1.5  # landing impact squashes
		_hop_y = 0.0
		_hop_v = 0.0
	_jelly_v += (-jelly_stiffness * _jelly - jelly_damping * _jelly_v) * dt
	_jelly = clampf(_jelly + _jelly_v * dt, -0.32, 0.55)
	var sy := 1.0 + _jelly
	var sx := 1.0 / sqrt(maxf(sy, 0.2))  # keep the volume
	visual.position.y = absf(sin(ph)) * bob_height * e + _hop_y
	visual.scale = Vector3(_facing * sx, sy, sx)

	_update_tool(delta)
	_update_face(delta)


# --- Held tools ---------------------------------------------------------------------

## Put a tool (Actions.TOOLS) in hand for `secs` seconds; "" drops it.
func hold(tool_name: String, secs := 2.2) -> void:
	if tool_name.is_empty():
		_tool_left = 0.0
		return
	_tool_left = secs
	if tool_name == _tool_name and _tool_part:
		return
	var info: Dictionary = Actions.TOOLS.get(tool_name, {})
	var tex := Actions.tool_texture(tool_name)
	if info.is_empty() or tex == null or not parts.has(tool_hand):
		return
	if _tool_part:
		_tool_part.queue_free()
	var p := PaperPart.new()
	p.name = "Tool"
	p.texture = tex
	var sz := Vector2(info.size[0], info.size[1])
	var grip := Vector2(info.grip[0], info.grip[1]) / sz
	p.pivot_px = grip * Vector2(tex.get_width(), tex.get_height())
	p.pixel_size = float(info.height) / tex.get_height()
	# in front of the arms and body, but behind the head so handles never cross the face
	p.layer = (parts["head"] as PaperPart).layer - 0.5 if parts.has("head") else 6.0
	add_child(p)
	_tool_part = p
	_tool_bottom = _art_bottom(tex)
	_tool_name = tool_name
	_tool_info = info
	_tool_pop = 0.0


func _update_tool(delta: float) -> void:
	if _tool_part == null:
		return
	_tool_left -= delta
	_tool_pop = move_toward(_tool_pop, 1.0 if _tool_left > 0.0 else 0.0, delta * (7.0 if _tool_left > 0.0 else 5.0))
	if _tool_pop <= 0.0 and _tool_left <= 0.0:
		_tool_part.queue_free()
		_tool_part = null
		_tool_name = ""
		return
	var hand: PaperPart = parts[tool_hand]
	var xf := hand.global_transform * hand.tip_transform()
	var along := Quaternion(xf.basis.orthonormalized())
	var upright := Quaternion(visual.global_basis.orthonormalized())
	var q := upright.slerp(along, float(_tool_info.get("follow", 1.0)))
	var b := Basis(q) * Basis(Vector3.BACK, deg_to_rad(float(_tool_info.get("rot", 0.0))))
	# pop in with an overshoot, shrink away when put down
	var s := _tool_pop
	var pop := s * (1.0 + 0.35 * sin(s * PI)) if _tool_left > 0.0 else s
	var placed := _keep_above_floor(b, xf.origin, maxf(pop, 0.01))
	_tool_part.global_transform = Transform3D(placed.basis.scaled(Vector3.ONE * maxf(pop, 0.01)), placed.origin)


## Keeps floor tools out of the floor when the hand gets low. "stand" tools
## (broom, mop, buffer) first slide up through the hand, the way a pole slips
## through your grip, then lean about the hand if that isn't enough, so the
## base rests on the floor. "squash" tools (the trash bag) squash a little and
## then sit on the floor.
func _keep_above_floor(b: Basis, grip: Vector3, pop: float) -> Transform3D:
	var mode := str(_tool_info.get("ground", ""))
	if mode.is_empty() or _tool_part == null:
		return Transform3D(b, grip)
	var reach := (_tool_bottom - _tool_part.pivot_px.y) * _tool_part.pixel_size * pop
	if reach <= 0.0:
		return Transform3D(b, grip)
	var floor_y := global_position.y + 0.01
	var u := b.y.normalized()
	var d := floor_y - (grip.y - u.y * reach)  # how far the base sinks into the floor
	if d <= 0.0:
		return Transform3D(b, grip)
	if mode == "squash":
		var k := clampf(1.0 - d / reach, 0.7, 1.0)
		var sunk := maxf(0.0, floor_y - (grip.y - u.y * reach * k))
		return Transform3D(Basis(b.x / sqrt(k), b.y * k, b.z), grip + Vector3.UP * sunk)
	var s := minf(d / u.y, reach * 0.55) if u.y > 0.2 else 0.0
	var r2 := reach - s
	if grip.y - u.y * r2 >= floor_y - 0.001:
		return Transform3D(b, grip + u * s)
	# still low: lean it about the hand, within the paper's own plane
	var n := b.z.normalized()
	var down := -u
	var side := n.cross(down)
	var R := Vector2(down.y, side.y).length()
	if R < 0.05:
		return Transform3D(b, grip + u * s)
	var want := clampf(-maxf(grip.y - floor_y, 0.02) / r2 / R, -1.0, 1.0)
	var phi := atan2(side.y, down.y)
	var t1 := wrapf(phi + acos(want), -PI, PI)
	var t2 := wrapf(phi - acos(want), -PI, PI)
	var lean := Basis(n, t1 if absf(t1) < absf(t2) else t2)
	return Transform3D(lean * b, grip + lean * (u * s))


## Lowest opaque pixel row of a tool's art (so the floor check ignores padding).
static var _bottoms := {}
static func _art_bottom(tex: Texture2D) -> float:
	var key := tex.resource_path
	if _bottoms.has(key):
		return _bottoms[key]
	var img := tex.get_image()
	var y := float(tex.get_height())
	if img:
		if img.is_compressed():
			img.decompress()
		var r := img.get_used_rect()
		y = float(r.end.y) * tex.get_height() / maxf(1.0, img.get_height())
	_bottoms[key] = y
	return y

# --- Face ---------------------------------------------------------------------------

## Move the mouth for `duration` seconds. With text, mouth shapes follow its
## vowels; without, it improvises. Ends back on the current mood.
func sing(duration: float, text := "") -> void:
	if faces.is_empty():
		return
	var shapes: Array[String] = []
	for c in text.to_lower():
		if c in "aeiou":
			shapes.append(c)
		elif c == "y":
			shapes.append("i")
	if shapes.is_empty():
		for i in maxi(1, int(duration / 0.13)):
			shapes.append("aeiou"[randi() % 5])
	var step := maxf(duration / shapes.size(), 0.06)
	_mouth_plan.clear()
	for i in shapes.size():
		_mouth_plan.append([i * step, shapes[i]])
		if step > 0.15:
			_mouth_plan.append([i * step + step * 0.75, ""])
	_mouth_plan.append([duration, ""])
	_mouth_t = 0.0


var _voice_shape := ""
var _voice_min := 0.0
var _voice_t := 0.0


## Drive the mouth from vocal loudness, every frame (0 = silent, ~1 = full
## voice). Opens on sound, picks a new vowel on each new syllable, shuts in
## the gaps. A sing() plan (from a note) takes priority while it runs.
func voice(level: float, delta: float) -> void:
	_voice_t += delta
	if level < 0.14:
		_voice_shape = ""
		_voice_min = level
		return
	_voice_min = minf(_voice_min, level)
	var new_syllable := _voice_shape.is_empty() or (level > _voice_min * 1.6 + 0.12 and _voice_t > 0.09)
	if new_syllable:
		var pick := _voice_shape
		while pick == _voice_shape:
			pick = "aeiou"[randi() % 5]
		_voice_shape = pick
		_voice_t = 0.0
		_voice_min = level


## Faces that hold still instead of lip-syncing (their own mouth stays on).
const LOCKED_FACES: Array[String] = ["startled"]


## "neutral" or "frown" (or any face name). With hold > 0, reverts afterwards.
func set_mood(m: String, hold := 0.0) -> void:
	if hold > 0.0:
		_mood_hold = hold
	else:
		_base_mood = m
		_mood_hold = 0.0
	mood = m


func _update_face(delta: float) -> void:
	if faces.is_empty() or face_part == null:
		return
	_blink_in -= delta
	if _blink_in <= 0.0:
		_blink_left = 0.11
		_blink_in = randf_range(2.0, 5.0) if randf() > 0.2 else 0.25
	_blink_left = maxf(0.0, _blink_left - delta)
	if _mood_hold > 0.0:
		_mood_hold -= delta
		if _mood_hold <= 0.0:
			mood = _base_mood
	var shape := ""
	if not _mouth_plan.is_empty():
		_mouth_t += delta
		for step: Array in _mouth_plan:
			if _mouth_t >= step[0]:
				shape = step[1]
		if _mouth_t >= _mouth_plan.back()[0]:
			_mouth_plan.clear()
			shape = ""
	if shape.is_empty() and _mouth_plan.is_empty():
		shape = _voice_shape
	if mood in LOCKED_FACES:
		shape = ""  # its eyes are the point; the vowel mouths would swap them out
	# A "<face>_blink" mood is drowsy: eyes stay shut (mouth still lip-syncs)
	# and the normal blink becomes a brief flutter open.
	var drowsy := mood.ends_with("_blink")
	var face := mood.trim_suffix("_blink") if drowsy else mood
	var shut := (_blink_left <= 0.0) if drowsy else (_blink_left > 0.0)
	var key := shape if not shape.is_empty() else face
	var tex: Texture2D = faces.get(key + "_blink") if shut else null
	if tex == null:
		tex = faces.get(key, faces.get(face, faces.get("neutral")))
	face_part.set_front_texture(tex)
