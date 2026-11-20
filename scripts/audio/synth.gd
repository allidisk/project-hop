class_name Synth
extends RefCounted
## Tiny procedural blips so the game has sound before real SFX/voice exists.

const RATE := 22050


static func blip(freq: float, dur: float, vol := 0.5, square := 0.0) -> AudioStreamWAV:
	var n := int(RATE * dur)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var t := float(i) / RATE
		var env := pow(1.0 - float(i) / n, 2.0)
		var s := sin(TAU * freq * t)
		s = lerpf(s, signf(s), square)
		data.encode_s16(i * 2, int(clampf(s * env * vol, -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = data
	return w
