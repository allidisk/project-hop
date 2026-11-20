class_name TeacherPortraits
extends RefCounted
## Pre-rendered teacher portraits for menus: renders the teacher's rig once
## (the same framing as the cutscene portraits), keeps the image, and hands
## out the texture. Falls back to the character's drawn portrait, then the
## placeholder face.

static var _cache := {}  # rig id / character id -> Texture2D


## Renders (or reuses) the portrait for a level's teacher. Needs a node in the
## tree to render with; awaits a couple of frames the first time.
static func of(level: Level, host: Node) -> Texture2D:
	var def: Dictionary = level.character("teacher")
	var key := str(def.get("rig", def.get("name", "?")))
	if _cache.has(key):
		return _cache[key]
	var tex: Texture2D = null
	var drawn: Dictionary = def.get("portraits", {})
	if drawn.has("neutral"):
		tex = AssetLoader.texture(str(drawn.neutral))
	elif RigBuilder.exists(str(def.get("rig", ""))):
		var p := Portrait.new()
		p.setup_rig(key, str(def.rig), "left")
		p.position = Vector2(-5000, -5000)  # off-screen while it renders
		host.add_child(p)
		p.set_emotion("neutral")
		for i in 4:
			await RenderingServer.frame_post_draw
		var img := p._vp.get_texture().get_image()
		tex = ImageTexture.create_from_image(img)
		p.queue_free()
	if tex == null:
		var ph: Dictionary = def.get("placeholder", {})
		tex = PlaceholderArt.portraits(Color.from_string(str(ph.get("outfit", "#888888")), Color.GRAY),
			Color.from_string(str(ph.get("skin", "#ffd29c")), Color.BISQUE)).neutral
	_cache[key] = tex
	return tex
