class_name Chart
extends RefCounted
## A song chart: call-and-response phrases. Each phrase = teacher's call
## (`notes`) over `length` beats starting at `start`, then the player's
## response over the next `length` beats. Note beats are relative to their half.
##
## A phrase with "solo": true is teacher-only (no response half, not scored).
## "sections": [{"b": 0, "title": "Step 1"}], "subtitles": [{"b": 0, "len": 4, "text": "...", "who": "teacher"}]
## Notes: {"b": 1.5, "btn": "south", "text": "kick", "act": "sweep", "clip": "03", "len": 1.0}
## ("act" = a named move from Actions, which overrides the button pose)
## (teacher uses text for the speech bubble; player uses optional lyric text).
## Player vocals: by default each player note plays its slice of the full
## player take, from the note up to the next player note (or the end of the
## response). "len" (beats) sets that slice's length instead; "clip" swaps in a
## separately recorded clip.
## Legacy array notes [beat, btn, text_or_clip, lyric] are also accepted.

class Note:
	var beat: float
	var button: String
	var text := ""
	var clip := ""
	## A named move (Actions) the character performs on this note, e.g. "sweep".
	var act := ""
	## Player notes: where this note's slice of the player take ends (absolute beat).
	var end_beat := 0.0
	var judged := false
	var grade := ""


class Phrase:
	var length: float
	var call_start: float
	var response_start: float
	var end_beat: float
	## Teacher-only bar: no player half, not scored.
	var solo := false
	var teacher: Array[Note] = []
	var player: Array[Note] = []

	## When the player's turn really opens: the response half, or earlier
	## if it starts with a pickup note (e.g. "I'll" just before the downbeat).
	func player_start() -> float:
		return minf(response_start, player[0].beat) if not player.is_empty() else response_start


## A named part of the song ("Step 1"); a title card shows when it starts.
class Section:
	var beat: float
	var title: String


## A caption line shown from `beat` for `length` beats.
class Subtitle:
	var beat: float
	var length: float
	var text: String
	var who: String  ## "teacher" | "player" | "" (colours the caption)


var title := "Untitled"
var bpm := 100.0
var offset := 0.0
var lead_in_beats := 4.0
var beats_per_bar := 4
var phrases: Array[Phrase] = []
var sections: Array[Section] = []
var subtitles: Array[Subtitle] = []


func end_beat() -> float:
	var e := 0.0
	for p in phrases:
		e = maxf(e, p.end_beat)
	for s in subtitles:
		e = maxf(e, s.beat + s.length)
	return e


## `meta` holds title/bpm/offset/lead_in/beats_per_bar; `chart_data` holds
## "phrases", "sections" and "subtitles".
static func from_dict(meta: Dictionary, chart_data: Dictionary) -> Chart:
	var c := Chart.new()
	c.title = str(meta.get("title", c.title))
	c.bpm = float(meta.get("bpm", c.bpm))
	c.offset = float(meta.get("offset", c.offset))
	c.lead_in_beats = float(meta.get("lead_in", c.lead_in_beats))
	c.beats_per_bar = int(meta.get("beats_per_bar", c.beats_per_bar))
	var cursor := 0.0
	for pd: Dictionary in chart_data.get("phrases", []):
		var p := Phrase.new()
		p.solo = bool(pd.get("solo", false))
		p.length = float(pd.get("length", 4))
		p.call_start = float(pd.get("start", cursor))
		p.response_start = p.call_start + p.length
		p.end_beat = p.response_start + (0.0 if p.solo else p.length)
		cursor = p.end_beat
		for nd: Variant in pd.get("notes", []):
			p.teacher.append(parse_note(p.call_start, nd, false))
		if not p.solo:
			for nd: Variant in pd.get("response", pd.get("notes", [])):
				p.player.append(parse_note(p.response_start, nd, pd.has("response")))
		p.teacher.sort_custom(func(a: Note, b: Note) -> bool: return a.beat < b.beat)
		p.player.sort_custom(func(a: Note, b: Note) -> bool: return a.beat < b.beat)
		for i in p.player.size():
			var n := p.player[i]
			var nxt := p.player[i + 1].beat if i + 1 < p.player.size() else p.end_beat
			# parse_note left an explicit "len" (beats) in end_beat, else 0
			n.end_beat = n.beat + n.end_beat if n.end_beat > 0.0 else nxt
		c.phrases.append(p)
	c.phrases.sort_custom(func(a: Phrase, b: Phrase) -> bool: return a.call_start < b.call_start)
	for sd: Dictionary in chart_data.get("sections", []):
		var s := Section.new()
		s.beat = float(sd.get("b", 0.0))
		s.title = str(sd.get("title", ""))
		c.sections.append(s)
	c.sections.sort_custom(func(a: Section, b: Section) -> bool: return a.beat < b.beat)
	for td: Dictionary in chart_data.get("subtitles", []):
		var t := Subtitle.new()
		t.beat = float(td.get("b", 0.0))
		t.length = float(td.get("len", 4.0))
		t.text = str(td.get("text", ""))
		t.who = str(td.get("who", ""))
		c.subtitles.append(t)
	c.subtitles.sort_custom(func(a: Subtitle, b: Subtitle) -> bool: return a.beat < b.beat)
	return c


static func parse_note(base: float, nd: Variant, is_player: bool) -> Note:
	var n := Note.new()
	if nd is Array:
		var a: Array = nd
		n.beat = base + float(a[0])
		n.button = str(a[1])
		if a.size() > 2:
			if is_player:
				n.clip = str(a[2])
			else:
				n.text = str(a[2])
		if a.size() > 3:
			n.text = str(a[3])
	elif nd is Dictionary:
		var d: Dictionary = nd
		n.beat = base + float(d.get("b", 0.0))
		n.button = str(d.get("btn", "south"))
		n.text = str(d.get("text", ""))
		n.clip = str(d.get("clip", ""))
		n.act = str(d.get("act", ""))
		n.end_beat = maxf(0.0, float(d.get("len", 0.0)))  # made absolute in from_dict
	return n
