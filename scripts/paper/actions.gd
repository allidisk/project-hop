class_name Actions
extends RefCounted
## Named moves a chart note can ask for ("act": "sweep"), shared by every
## character. Each move has two poses that alternate on repeated hits (so
## "sweep, sweep, sweep" swings back and forth) and an optional tool that
## pops into the character's hand.
##
## Poses are offsets from each part's rest, like rig poses:
##   rot = [pitch, yaw, roll] degrees; +roll = counter-clockwise on screen.
##   For front-facing rigs: arm_r is on screen right (+roll raises it),
##   arm_l on screen left (-roll raises it).
## Part names follow the sliced rigs (torso/head/arm_l/arm_r/leg_l/leg_r);
## "puppet" turns the whole doll. Placeholder rigs map torso -> body.
## A rig can override any pose by defining "<act>_a" / "<act>_b" in its
## own rig_source.json poses.

const ACTIONS := {
	"sweep": {"tool": "broom", "label": "Sweep", "poses": [
		{"puppet": {"rot": [0, 14, 0]}, "torso": {"rot": [8, 0, 10], "bend": 12},
			"arm_r": {"rot": [-15, 0, 14], "bend": -18}, "arm_l": {"rot": [-25, 0, 40], "bend": 25},
			"head": {"rot": [0, 10, -8]}, "leg_l": {"rot": [0, 0, -10]}, "leg_r": {"rot": [0, 0, 6]}},
		{"puppet": {"rot": [0, -14, 0]}, "torso": {"rot": [8, 0, -10], "bend": -12},
			"arm_r": {"rot": [-15, 0, -32], "bend": 18}, "arm_l": {"rot": [-25, 0, -5], "bend": -10},
			"head": {"rot": [0, -10, 8]}, "leg_l": {"rot": [0, 0, -6]}, "leg_r": {"rot": [0, 0, 10]}},
	]},
	"mop": {"tool": "mop", "label": "Mop", "poses": [
		{"puppet": {"rot": [10, 0, 0]}, "torso": {"rot": [20, 0, 4], "curl": 18, "scale": [1.1, 0.9]},
			"arm_r": {"rot": [-45, 0, 8], "curl": 30}, "arm_l": {"rot": [-45, 0, 10], "curl": 30},
			"head": {"rot": [-10, 0, 0]}, "leg_l": {"rot": [0, 0, -18], "bend": -15}, "leg_r": {"rot": [0, 0, 18], "bend": 15}},
		{"puppet": {"rot": [-4, 0, 0]}, "torso": {"rot": [4, 0, -4], "curl": -8, "scale": [0.92, 1.1]},
			"arm_r": {"rot": [-10, 0, -28], "curl": 10}, "arm_l": {"rot": [-10, 0, 25], "curl": 10},
			"head": {"rot": [6, 0, 4]}},
	]},
	"wipe": {"tool": "rag", "label": "Wipe", "poses": [
		{"torso": {"rot": [10, -14, -6], "bend": -8}, "arm_r": {"rot": [-55, 0, 55], "bend": -25, "curl": 20},
			"arm_l": {"rot": [0, 0, 20]}, "head": {"rot": [8, -18, -6]}},
		{"torso": {"rot": [10, -8, 4], "bend": 8}, "arm_r": {"rot": [-55, 0, 95], "bend": -45, "curl": 30, "scale": [0.9, 1.2]},
			"arm_l": {"rot": [0, 0, 10]}, "head": {"rot": [8, -10, 6]}},
	]},
	"dry": {"tool": "towel", "label": "Dry", "poses": [
		{"torso": {"rot": [6, 0, 4]}, "arm_r": {"rot": [-50, 0, 45], "curl": 30, "bend": -20},
			"arm_l": {"rot": [-50, 0, -60], "curl": 30, "bend": 20}, "head": {"rot": [10, 0, 6]}},
		{"torso": {"rot": [6, 0, -4]}, "arm_r": {"rot": [-50, 0, 75], "curl": 30, "bend": -30},
			"arm_l": {"rot": [-50, 0, -30], "curl": 30, "bend": 10}, "head": {"rot": [10, 0, -6]}},
	]},
	"spray": {"tool": "spray_bottle", "label": "Spray", "poses": [
		{"puppet": {"rot": [0, -12, 0]}, "torso": {"rot": [0, -10, -6]}, "arm_r": {"rot": [-60, 0, 88], "bend": -6},
			"arm_l": {"rot": [10, 0, 30]}, "head": {"rot": [0, -16, -8]}},
		{"puppet": {"rot": [0, -16, 0]}, "torso": {"rot": [-4, -14, -8], "scale": [0.94, 1.08]},
			"arm_r": {"rot": [-60, 0, 100], "bend": -14, "scale": [0.9, 1.2]}, "arm_l": {"rot": [10, 0, 40]},
			"head": {"rot": [0, -20, -4], "scale": [1.08, 0.94]}},
	]},
	"bag": {"tool": "trash_bag", "label": "Bag", "poses": [
		{"puppet": {"rot": [12, 0, 0]}, "torso": {"rot": [22, 0, 0], "curl": 22, "scale": [1.14, 0.84]},
			"arm_r": {"rot": [-20, 0, -15], "curl": 20}, "arm_l": {"rot": [-20, 0, 15], "curl": 20},
			"head": {"rot": [-12, 0, 0]}, "leg_l": {"rot": [0, 0, -20], "bend": -22}, "leg_r": {"rot": [0, 0, 20], "bend": 22}},
		{"puppet": {"rot": [-6, 0, 0]}, "torso": {"rot": [-10, 0, -8], "scale": [0.88, 1.16]},
			"arm_r": {"rot": [-30, 0, 150], "bend": -20}, "arm_l": {"rot": [-10, 0, -30]},
			"head": {"rot": [-14, 0, -6], "scale": [0.92, 1.1]}},
	]},
	"sort": {"tool": "book", "label": "Sort", "poses": [
		{"torso": {"rot": [-8, 0, -6], "scale": [0.88, 1.18]}, "arm_r": {"rot": [-25, 0, 150], "bend": -10, "scale": [0.9, 1.2]},
			"arm_l": {"rot": [0, 0, -20]}, "head": {"rot": [-18, 0, -4]},
			"leg_l": {"scale": [0.9, 1.12]}, "leg_r": {"scale": [0.9, 1.12]}},
		{"torso": {"rot": [-4, 10, 4]}, "arm_r": {"rot": [-35, 0, 115], "bend": -20},
			"arm_l": {"rot": [-30, 0, -70], "bend": 15}, "head": {"rot": [-10, 12, 4]}},
	]},
	"wax": {"tool": "buffer", "label": "Wax", "poses": [
		{"puppet": {"rot": [6, 22, 0]}, "torso": {"rot": [14, 0, 10], "bend": 10},
			"arm_r": {"rot": [-30, 0, 20], "curl": 20}, "arm_l": {"rot": [-30, 0, 30], "curl": 20},
			"leg_l": {"rot": [0, 0, -16], "bend": -18}, "leg_r": {"rot": [0, 0, 16], "bend": 18}, "head": {"rot": [0, 14, -8]}},
		{"puppet": {"rot": [6, -22, 0]}, "torso": {"rot": [14, 0, -10], "bend": -10},
			"arm_r": {"rot": [-30, 0, -5], "curl": 20}, "arm_l": {"rot": [-30, 0, -10], "curl": 20},
			"leg_l": {"rot": [0, 0, -16], "bend": -18}, "leg_r": {"rot": [0, 0, 16], "bend": 18}, "head": {"rot": [0, -14, 8]}},
	]},
	"cheer": {"tool": "", "label": "Cheer", "poses": [
		{"torso": {"rot": [-10, 0, -6], "scale": [0.88, 1.18]}, "arm_r": {"rot": [-20, 0, 150], "bend": -20},
			"arm_l": {"rot": [-10, 0, -30]}, "head": {"rot": [-16, 0, -8]}},
		{"torso": {"rot": [-10, 0, 6], "scale": [0.88, 1.18]}, "arm_r": {"rot": [-20, 0, 140], "bend": -20},
			"arm_l": {"rot": [-20, 0, -140], "bend": 20}, "head": {"rot": [-16, 0, 8]}},
	]},
	"point": {"tool": "", "label": "Point", "poses": [
		{"puppet": {"rot": [0, -10, 0]}, "torso": {"rot": [0, -12, -6]}, "arm_r": {"rot": [-55, -20, 90], "bend": -8, "scale": [0.9, 1.2]},
			"arm_l": {"rot": [0, 0, 30], "bend": 20}, "head": {"rot": [-6, -14, -10]}},
		{"puppet": {"rot": [0, 10, 0]}, "torso": {"rot": [0, 12, 6]}, "arm_l": {"rot": [-55, 20, -90], "bend": 8, "scale": [0.9, 1.2]},
			"arm_r": {"rot": [0, 0, -30], "bend": -20}, "head": {"rot": [-6, 14, 10]}},
	]},
}

## Held tools. Art lives in res://assets/sprites/props/tools/<name>.png, drawn
## upright (top of the tool at the top of the image). "grip" = the pixel
## where the hand holds it; "height" = how tall it is in the world (metres);
## "follow" 1 = swings with the arm, 0 = stays upright (bottles, books);
## "rot" = extra tilt in degrees; "ground" keeps it out of the floor when the
## hand gets low: "stand" leans it so the base rests on the floor, "squash"
## sets it down and squashes it.
const TOOLS := {
	"broom": {"size": [90, 430], "grip": [45, 130], "height": 1.4, "follow": 0.45, "rot": 0.0, "ground": "stand"},
	"mop": {"size": [110, 430], "grip": [55, 130], "height": 1.4, "follow": 0.45, "rot": 0.0, "ground": "stand"},
	"rag": {"size": [130, 100], "grip": [65, 40], "height": 0.34, "follow": 0.3, "rot": 0.0},
	"towel": {"size": [130, 190], "grip": [65, 18], "height": 0.6, "follow": 0.25, "rot": 0.0},
	"spray_bottle": {"size": [140, 230], "grip": [60, 104], "height": 0.5, "follow": 0.0, "rot": 0.0},
	"trash_bag": {"size": [210, 240], "grip": [105, 40], "height": 0.72, "follow": 0.2, "rot": 0.0, "ground": "squash"},
	"book": {"size": [150, 190], "grip": [75, 160], "height": 0.44, "follow": 0.0, "rot": -8.0},
	"buffer": {"size": [260, 440], "grip": [130, 58], "height": 1.45, "follow": 0.35, "rot": 0.0, "ground": "stand"},
}

const TOOLS_DIR := "res://assets/sprites/props/tools"


static func names() -> Array[String]:
	var out: Array[String] = []
	for k: String in ACTIONS:
		out.append(k)
	return out


static func tool_texture(tool_name: String) -> Texture2D:
	return AssetLoader.texture(TOOLS_DIR.path_join(tool_name + ".png"))
