class_name VocalEnvelope
extends RefCounted
## Loudness of a vocal stem over time (RATE values per second, ~0..1),
## decoded once and cached. Drives lip-sync: a character's mouth opens
## whenever their stem is singing, notes or not.

const RATE := 100.0
static var _cache := {}


static func of(stream: AudioStream) -> PackedFloat32Array:
	if stream == null:
		return PackedFloat32Array()
	var key: String = stream.resource_path if not stream.resource_path.is_empty() else str(stream.get_instance_id())
	if _cache.has(key):
		return _cache[key]
	var rate := AudioServer.get_mix_rate()
	var hop := int(rate / RATE)
	var pb := stream.instantiate_playback()
	pb.start(0.0)
	var frames := int(stream.get_length() * RATE)
	var env := PackedFloat32Array()
	env.resize(frames)
	var acc := 0.0
	var n := 0
	var f := 0
	while f < frames:
		var buf: PackedVector2Array = pb.mix_audio(1.0, 4096)
		if buf.is_empty():
			break
		for k in range(0, buf.size(), 4):
			var s := buf[k]
			acc += s.x * s.x + s.y * s.y
			n += 1
			if n * 4 >= hop:
				if f < frames:
					env[f] = sqrt(acc / (n * 2))
				f += 1
				acc = 0.0
				n = 0
	# normalise so a typical loud syllable is ~1
	var sorted := env.duplicate()
	sorted.sort()
	var ref := sorted[int(sorted.size() * 0.97)] if sorted.size() > 0 else 1.0
	if ref > 0.0001:
		for i in env.size():
			env[i] = minf(env[i] / ref, 1.5)
	_cache[key] = env
	return env


## Loudness at a time (seconds into the stem).
static func at(env: PackedFloat32Array, t: float) -> float:
	var i := int(t * RATE)
	return env[i] if i >= 0 and i < env.size() else 0.0
