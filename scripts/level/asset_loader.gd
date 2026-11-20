class_name AssetLoader
extends RefCounted
## Loads audio/images from either imported res:// resources or raw files
## anywhere on disk (Studio projects, freshly extracted level packages).

static var _cache := {}


static func audio(path: String) -> AudioStream:
	if path.is_empty():
		return null
	if _cache.has(path):
		return _cache[path]
	var s: AudioStream = null
	if path.begins_with("res://") and ResourceLoader.exists(path):
		s = load(path)
	elif FileAccess.file_exists(path):
		match path.get_extension().to_lower():
			"wav":
				s = AudioStreamWAV.load_from_file(path)
			"ogg":
				s = AudioStreamOggVorbis.load_from_file(path)
			"mp3":
				var m := AudioStreamMP3.new()
				m.data = FileAccess.get_file_as_bytes(path)
				s = m
	if s == null:
		push_warning("Could not load audio: %s" % path)
	else:
		_cache[path] = s
	return s


static func texture(path: String) -> Texture2D:
	if path.is_empty():
		return null
	if _cache.has(path):
		return _cache[path]
	var t: Texture2D = null
	if path.begins_with("res://") and ResourceLoader.exists(path):
		t = load(path)
	elif FileAccess.file_exists(path):
		var img := Image.load_from_file(path)
		if img:
			t = ImageTexture.create_from_image(img)
	if t == null:
		push_warning("Could not load image: %s" % path)
	else:
		_cache[path] = t
	return t


static func clear_cache() -> void:
	_cache.clear()
