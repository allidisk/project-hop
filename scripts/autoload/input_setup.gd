extends Node
## Registers the game's input actions at startup so controller + keyboard
## bindings live in one readable place instead of project.godot blobs.

const BUTTONS: Array[String] = ["north", "east", "south", "west", "l", "r"]

const BINDINGS := {
	"btn_north": {"keys": [KEY_W, KEY_UP], "joy": [JOY_BUTTON_Y]},
	"btn_east": {"keys": [KEY_D, KEY_RIGHT], "joy": [JOY_BUTTON_B]},
	"btn_south": {"keys": [KEY_S, KEY_DOWN], "joy": [JOY_BUTTON_A]},
	"btn_west": {"keys": [KEY_A, KEY_LEFT], "joy": [JOY_BUTTON_X]},
	"btn_l": {"keys": [KEY_Q, KEY_Z], "joy": [JOY_BUTTON_LEFT_SHOULDER]},
	"btn_r": {"keys": [KEY_E, KEY_X], "joy": [JOY_BUTTON_RIGHT_SHOULDER]},
	"start": {"keys": [KEY_ENTER, KEY_SPACE], "joy": [JOY_BUTTON_START]},
	"skip": {"keys": [KEY_ESCAPE, KEY_BACKSPACE], "joy": [JOY_BUTTON_BACK]},
	# menu extras: delete a save (X / Delete), switch save in Freeplay (Y / Tab)
	"menu_delete": {"keys": [KEY_DELETE], "joy": [JOY_BUTTON_X]},
	"menu_switch": {"keys": [KEY_TAB], "joy": [JOY_BUTTON_Y]},
}


func _enter_tree() -> void:
	for action: String in BINDINGS:
		if not InputMap.has_action(action):
			InputMap.add_action(action, 0.5)
		for key: int in BINDINGS[action]["keys"]:
			var ev := InputEventKey.new()
			ev.physical_keycode = key
			InputMap.action_add_event(action, ev)
		for btn: int in BINDINGS[action]["joy"]:
			var jev := InputEventJoypadButton.new()
			jev.button_index = btn
			jev.device = -1
			InputMap.action_add_event(action, jev)
	# Godot's built-in menu actions are keyboard-only for confirm/back:
	# give them the controller's A / Start (confirm) and B / Back (back).
	for pair: Array in [["ui_accept", JOY_BUTTON_A], ["ui_accept", JOY_BUTTON_START],
			["ui_cancel", JOY_BUTTON_B], ["ui_cancel", JOY_BUTTON_BACK]]:
		var ev := InputEventJoypadButton.new()
		ev.button_index = pair[1]
		ev.device = -1
		if not InputMap.action_has_event(pair[0], ev):
			InputMap.action_add_event(pair[0], ev)
