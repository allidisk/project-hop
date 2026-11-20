class_name Voice
extends RefCounted
## Babble voice: a vowel blip per letter as dialogue types out.
## Each character gets 5 synthesized vowel clips (a e i o u) at their own
## pitch, built with additive synthesis shaped by real vowel formants,
## so no recorded audio is needed. Swap in recorded clips later via `clips`.

const RATE := 22050
const VOWELS := "aeiou"
## [frequency Hz, strength] for the first three formants of each vowel.
const FORMANTS := {
	"a": [[730.0, 1.0], [1090.0, 0.55], [2440.0, 0.2]],
	"e": [[530.0, 1.0], [1840.0, 0.5], [2480.0, 0.2]],
	"i": [[300.0, 1.0], [2290.0, 0.45], [3010.0, 0.2]],
	"o": [[570.0, 1.0], [840.0, 0.65], [2410.0, 0.12]],
	"u": [[320.0, 1.0], [870.0, 0.4], [2240.0, 0.1]],
}

## Accepted file names for each vowel when loading recorded clips.
const CLIP_NAMES := {
	"a": ["a", "ah"], "e": ["e", "eh"], "i": ["i", "ee"], "o": ["o", "oh"], "u": ["u", "oo", "uu"],
}
const CLIP_EXTS := ["ogg", "wav", "mp3"]

var clips := {}  ## vowel -> AudioStream


func _init(pitch_hz := 220.0, clip_len := 0.075) -> void:
	for v: String in FORMANTS:
		clips[v] = synth_vowel(v, pitch_hz, clip_len)


## Replace synthesized vowels with recorded ones found in `dir`
## (e.g. a.ogg, e.ogg, i.ogg, o.ogg, oo.ogg). Missing vowels stay synthesized.
## Returns how many vowels were loaded.
func load_clips(dir: String) -> int:
	var found := 0
	for v: String in CLIP_NAMES:
		var path := _find_clip(dir, CLIP_NAMES[v])
		if not path.is_empty():
			clips[v] = AssetLoader.audio(path)
			found += 1
	if found < CLIP_NAMES.size():
		push_warning("Voice '%s': only %d/5 vowel clips found, rest are synthesized." % [dir, found])
	return found


static func _find_clip(dir: String, names: Array) -> String:
	for n: String in names:
		for ext: String in CLIP_EXTS:
			var p := dir.path_join("%s.%s" % [n, ext])
			if ResourceLoader.exists(p) or FileAccess.file_exists(p):
				return p
	return ""


## Which vowel a character of text should "say". Consonants borrow the
## nearest vowel in their word, so "hello" babbles e-e-e-o-o.
static func vowel_for(text: String, idx: int) -> String:
	var c := text[idx].to_lower()
	if c in VOWELS:
		return c
	if c == "y":
		return "i"
	if not _is_letter(c):
		return ""
	for j in range(idx + 1, mini(idx + 4, text.length())):
		var n := text[j].to_lower()
		if not _is_letter(n):
			break
		if n in VOWELS:
			return n
	for j in range(idx - 1, maxi(idx - 4, -1), -1):
		var n := text[j].to_lower()
		if not _is_letter(n):
			break
		if n in VOWELS:
			return n
	return "a"


static func _is_letter(c: String) -> bool:
	return c.to_lower() != c.to_upper()


static func synth_vowel(v: String, f0: float, dur: float) -> AudioStreamWAV:
	var amps: Array[float] = []
	var k := 1
	while k * f0 < 5000.0:
		var f := k * f0
		var a := 0.03 / k
		for fm: Array in FORMANTS[v]:
			var bw: float = fm[0] * 0.1 + 50.0
			a += fm[1] * exp(-pow((f - fm[0]) / bw, 2.0))
		amps.append(a)
		k += 1

	var n := int(RATE * dur)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var peak := 0.0001
	var phase := 0.0
	for i in n:
		var p := float(i) / n
		phase += TAU * f0 * (1.0 + 0.05 * (1.0 - p)) / RATE  # slight downward glide
		var s := 0.0
		for h in amps.size():
			s += amps[h] * sin(phase * (h + 1))
		s *= minf(1.0, i / (RATE * 0.006)) * pow(1.0 - p, 1.5)
		buf[i] = s
		peak = maxf(peak, absf(s))

	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		data.encode_s16(i * 2, int(buf[i] / peak * 0.6 * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.data = data
	return w
