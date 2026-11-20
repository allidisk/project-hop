extends SceneTree
## Installs a Hop Studio level package into res://levels/<id>/.
## Usage: Godot --headless --path . -s res://tools/import_level.gd -- path/to/level.zip


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		print("usage: -s res://tools/import_level.gd -- path/to/level.zip")
		quit(1)
		return
	var zip := args[0]
	var man := LevelPackage.read_manifest(zip)
	if man.is_empty():
		print("Not a level package: ", zip)
		quit(1)
		return
	var id := str(man.get("id", "level")).validate_filename()
	var dest := "res://levels/%s" % id
	var err := LevelPackage.extract_zip(zip, dest)
	if err.is_empty():
		print("Imported '%s' into %s" % [man.get("title", id), dest])
		quit(0)
	else:
		print(err)
		quit(1)
