class_name PlaceholderArt
extends RefCounted
## Generates stand-in paper cut-out textures and rigs until real PNGs arrive.
## The rig layout here is the template real characters will follow.

const INK := Color("2b1d14")
const PAPER := Color("fffaf0")


## Rounded card with a dark ink outline and a white paper-cut border.
static func card(w: int, h: int, fill: Color, roundness := 0.35, ink_px := 5.0, paper_px := 5.0) -> Image:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var inset := paper_px + ink_px
	var r := minf(w, h) * roundness
	for y in h:
		for x in w:
			var d := _rr_dist(x + 0.5, y + 0.5, w, h, r) # <0 inside the outer edge
			if d <= -inset:
				img.set_pixel(x, y, fill)
			elif d <= -paper_px:
				img.set_pixel(x, y, INK)
			elif d <= 0.0:
				img.set_pixel(x, y, PAPER)
	return img


static func dot(img: Image, c: Vector2, r: float, col: Color) -> void:
	for y in range(int(c.y - r), int(c.y + r) + 1):
		for x in range(int(c.x - r), int(c.x + r) + 1):
			if x >= 0 and y >= 0 and x < img.get_width() and y < img.get_height() \
					and Vector2(x + 0.5, y + 0.5).distance_to(c) <= r:
				img.set_pixel(x, y, col)


static func tex(img: Image) -> ImageTexture:
	return ImageTexture.create_from_image(img)


static func _rr_dist(px: float, py: float, w: float, h: float, r: float) -> float:
	var qx := absf(px - w * 0.5) - (w * 0.5 - r)
	var qy := absf(py - h * 0.5) - (h * 0.5 - r)
	return Vector2(maxf(qx, 0.0), maxf(qy, 0.0)).length() + minf(maxf(qx, qy), 0.0) - r


static func part(parent: Node3D, part_name: String, texture: Texture2D, pivot: Vector2, pos: Vector3, layer: int) -> PaperPart:
	var p := PaperPart.new()
	p.name = part_name
	p.texture = texture
	p.pivot_px = pivot
	p.layer = layer
	p.position = pos
	parent.add_child(p)
	return p


## Six-part humanoid: body(hips pivot) > head, arm_l, arm_r; legs off the Visual root.
## Faces +x by default (eyes are offset right).
static func build_rig(rig_name: String, outfit: Color, skin: Color) -> PaperRig:
	var rig := PaperRig.new()
	rig.name = rig_name
	var vis := Node3D.new()
	vis.name = "Visual"
	rig.add_child(vis)
	rig.visual = vis

	var limb := tex(card(50, 130, outfit.darkened(0.25), 0.5))
	var arm := tex(card(46, 150, skin, 0.5))
	var body_img := card(170, 230, outfit, 0.3)
	var head_img := card(180, 170, skin, 0.45)
	dot(head_img, Vector2(110, 75), 11, INK)
	dot(head_img, Vector2(150, 75), 11, INK)
	dot(head_img, Vector2(138, 118), 7, outfit.darkened(0.3))

	part(vis, "leg_l", limb, Vector2(25, 12), Vector3(-0.14, 0.62, 0), 0)
	part(vis, "leg_r", limb, Vector2(25, 12), Vector3(0.14, 0.62, 0), 0)
	var body := part(vis, "body", tex(body_img), Vector2(85, 220), Vector3(0, 0.55, 0), 1)
	part(body, "arm_l", arm, Vector2(23, 14), Vector3(-0.36, 0.95, 0), 2)
	part(body, "arm_r", arm, Vector2(23, 14), Vector3(0.36, 0.95, 0), 2)
	part(body, "head", tex(head_img), Vector2(90, 160), Vector3(0, 1.05, 0), 3)

	# A little roll on every sheet so nothing reads as perfectly flat.
	PaperRig.apply_rest(body, {"wrap": 24})
	PaperRig.apply_rest(body.get_node("head"), {"wrap": 30})
	for arm_name in ["arm_l", "arm_r"]:
		PaperRig.apply_rest(body.get_node(arm_name), {"bend": 8 if arm_name == "arm_l" else -8, "wrap": 10})

	# Offsets from rest. rot = [pitch, yaw, roll]; +roll = counter-clockwise on screen.
	# The parts are named body/head/arm_*/leg_* ("body" is the torso sheet);
	# "puppet" would turn the whole doll.
	rig.poses = {
		"north": {"arm_l": {"rot": [-30, 0, -160], "bend": 30, "curl": 25}, "arm_r": {"rot": [-30, 0, 160], "bend": -30, "curl": 25},
			"head": {"rot": [-14, 0, 0]}, "body": {"rot": [-8, 0, 0], "curl": -12}},
		"east": {"arm_r": {"rot": [-45, -25, 95], "bend": -12, "curl": 40}, "arm_l": {"rot": [10, 0, 25], "bend": 30},
			"body": {"rot": [0, -24, -6], "bend": -10}, "head": {"rot": [0, -24, -8]}},
		"west": {"arm_l": {"rot": [-45, 25, -95], "bend": 12, "curl": 40}, "arm_r": {"rot": [10, 0, -25], "bend": -30},
			"body": {"rot": [0, 24, 6], "bend": 10}, "head": {"rot": [0, 24, 8]}},
		"south": {"body": {"rot": [14, 0, 0], "curl": 18}, "head": {"rot": [-12, 0, 0]},
			"arm_l": {"rot": [-50, 0, -40], "bend": 45, "curl": 30}, "arm_r": {"rot": [-50, 0, 40], "bend": -45, "curl": 30},
			"leg_l": {"rot": [0, 0, -20], "bend": -22}, "leg_r": {"rot": [0, 0, 20], "bend": 22}},
		"l": {"arm_l": {"rot": [-65, 30, -60], "bend": 15, "curl": 45}, "head": {"rot": [0, 28, 12]}, "body": {"rot": [0, 24, 4]}},
		"r": {"arm_r": {"rot": [-65, -30, 60], "bend": -15, "curl": 45}, "head": {"rot": [0, -28, -12]}, "body": {"rot": [0, -24, -4]}},
		"miss": {"body": {"rot": [20, 0, 8], "curl": 22}, "head": {"rot": [16, 0, 18]},
			"arm_l": {"rot": [12, 0, 25], "bend": -12}, "arm_r": {"rot": [12, 0, -25], "bend": 12}},
	}
	# Squash & stretch per pose: [across, along] each sheet's length.
	var stretch := {
		"north": {"body": [0.86, 1.22], "head": [0.9, 1.16], "arm_l": [0.9, 1.2], "arm_r": [0.9, 1.2]},
		"east": {"body": [1.1, 0.94], "arm_r": [0.85, 1.3]},
		"west": {"body": [1.1, 0.94], "arm_l": [0.85, 1.3]},
		"south": {"body": [1.22, 0.78], "head": [1.16, 0.86], "leg_l": [1.12, 0.82], "leg_r": [1.12, 0.82]},
		"l": {"arm_l": [0.85, 1.28], "head": [0.94, 1.1]},
		"r": {"arm_r": [0.85, 1.28], "head": [0.94, 1.1]},
		"miss": {"body": [1.14, 0.84], "head": [1.12, 0.86]},
	}
	for pose_name: String in stretch:
		for part_name: String in stretch[pose_name]:
			if not rig.poses[pose_name].has(part_name):
				rig.poses[pose_name][part_name] = {}
			rig.poses[pose_name][part_name]["scale"] = stretch[pose_name][part_name]
	return rig


## Stand-in bust portraits, one per emotion: {"neutral": tex, "happy": tex, ...}.
static func portraits(outfit: Color, skin: Color) -> Dictionary:
	var base := Image.create(380, 460, false, Image.FORMAT_RGBA8)
	base.fill(Color(0, 0, 0, 0))
	var body := card(320, 200, outfit, 0.35, 7.0, 7.0)
	base.blend_rect(body, Rect2i(Vector2i.ZERO, body.get_size()), Vector2i(30, 260))
	var head := card(280, 260, skin, 0.45, 7.0, 7.0)
	base.blend_rect(head, Rect2i(Vector2i.ZERO, head.get_size()), Vector2i(50, 20))
	dot(base, Vector2(240, 130), 16, INK)
	dot(base, Vector2(300, 130), 16, INK)
	var mouth := outfit.darkened(0.35)
	var out := {}
	for emotion: String in ["neutral", "happy", "surprised", "sad"]:
		var img := base.duplicate() as Image
		match emotion:
			"neutral":
				dot(img, Vector2(275, 200), 10, mouth)
			"happy":
				for i in 9:
					var a := lerpf(0.15, PI - 0.15, i / 8.0)
					dot(img, Vector2(275, 185) + Vector2(cos(a), sin(a)) * 32.0, 8, mouth)
			"surprised":
				dot(img, Vector2(275, 210), 22, INK)
				dot(img, Vector2(275, 210), 14, Color("d9606a"))
			"sad":
				for i in 7:
					var a := lerpf(PI + 0.5, TAU - 0.5, i / 6.0)
					dot(img, Vector2(275, 235) + Vector2(cos(a), sin(a)) * 28.0, 7, mouth)
		out[emotion] = tex(img)
	return out


## A flat background prop (bush, cloud, sign) standing on the floor.
static func flat(parent: Node3D, img: Image, pos: Vector3, pixel_size := 0.01) -> PaperPart:
	var p := PaperPart.new()
	p.texture = tex(img)
	p.pivot_px = Vector2(img.get_width() * 0.5, img.get_height())
	p.pixel_size = pixel_size
	p.position = pos
	parent.add_child(p)
	return p
