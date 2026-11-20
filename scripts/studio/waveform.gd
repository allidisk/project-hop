class_name Waveform
extends RefCounted
## Peak envelope of a WAV for drawing on the chart timeline.
## (OGG/MP3 can't be decoded from GDScript; use WAV for tracks you want to see.)

const PER_SEC := 200


static func peaks(stream: AudioStream) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	if not stream is AudioStreamWAV:
		return out
	var w := stream as AudioStreamWAV
	var bytes_per := 0
	match w.format:
		AudioStreamWAV.FORMAT_16_BITS:
			bytes_per = 2
		AudioStreamWAV.FORMAT_8_BITS:
			bytes_per = 1
		_:
			return out
	var ch := 2 if w.stereo else 1
	var frame_bytes := bytes_per * ch
	var data := w.data
	var frames := data.size() / frame_bytes
	var bucket := maxi(1, w.mix_rate / PER_SEC)
	var step := maxi(1, bucket / 24)  # sample sparsely; plenty for a display
	out.resize(ceili(float(frames) / bucket))
	var peak := 0.0001
	for bi in out.size():
		var m := 0.0
		var f := bi * bucket
		var end := mini(f + bucket, frames)
		while f < end:
			var v := 0.0
			if bytes_per == 2:
				v = absf(data.decode_s16(f * frame_bytes) / 32768.0)
			else:
				v = absf(data.decode_s8(f * frame_bytes) / 128.0)
			m = maxf(m, v)
			f += step
		out[bi] = m
		peak = maxf(peak, m)
	for i in out.size():
		out[i] = out[i] / peak
	return out
