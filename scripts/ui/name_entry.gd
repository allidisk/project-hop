class_name NameEntry
extends Control
## Arcade-style name entry: a letter grid you move around with the D-pad /
## arrows. A types the highlighted letter, B erases (or cancels when empty),
## Start or the END key finishes. On a keyboard you can also just type, with
## Backspace to erase, Enter to finish and Esc to cancel.

signal finished(entered: String)
signal cancelled

const ROWS := ["ABCDEFGHIJ", "KLMNOPQRST", "UVWXYZ.!?-", "0123456789"]
const SPECIAL := ["SPACE", "DEL", "END"]   # the bottom row
const CELL := Vector2(92, 82)

var text := ""
var max_len := Game.NAME_MAX
var _row := 0
var _col := 0
var _cells: Array = []   # [row][col] -> PanelContainer
var _name_label: Label
var _blink := 0.0
var _sfx: AudioStreamPlayer


func _ready() -> void:
	top_level = true  # cover the whole screen whatever its parent
	position = Vector2.ZERO
	size = Vector2(1920, 1080)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0.05, 0.05, 0.12, 0.72)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var card := PaperUI.card(PaperUI.PAPER, 8, 26, Vector4(50, 26, 50, 30))
	add_child(card)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 16)
	card.add_child(box)
	box.add_child(PaperUI.label("ENTER YOUR NAME", 54, PaperUI.INK, HORIZONTAL_ALIGNMENT_CENTER))
	_name_label = PaperUI.label("", 72, PaperUI.INK, HORIZONTAL_ALIGNMENT_CENTER)
	_name_label.add_theme_font_override("font", _mono())
	box.add_child(_name_label)
	var grid := VBoxContainer.new()
	grid.add_theme_constant_override("separation", 8)
	box.add_child(grid)
	for r in ROWS.size() + 1:
		var row := HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_theme_constant_override("separation", 8)
		grid.add_child(row)
		var items: Array = SPECIAL if r == ROWS.size() else Array(ROWS[r].split(""))
		var cells: Array = []
		for c in items.size():
			var cell := PaperUI.card(PaperUI.PAPER, 5, 14, Vector4(8, 2, 8, 4))
			cell.custom_minimum_size = Vector2(CELL.x * (2.5 if r == ROWS.size() else 1.0), CELL.y)
			var l := PaperUI.label(str(items[c]), 40 if r < ROWS.size() else 32, PaperUI.INK, HORIZONTAL_ALIGNMENT_CENTER)
			l.add_theme_font_override("font", _mono())
			cell.add_child(l)
			var rr := r
			var cc := c
			cell.mouse_entered.connect(func() -> void: _move_to(rr, cc))
			cell.gui_input.connect(func(e: InputEvent) -> void:
				if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
					_move_to(rr, cc)
					_press())
			row.add_child(cell)
			cells.append(cell)
		_cells.append(cells)
	box.add_child(PaperUI.label("D-pad / arrows  move     A  type     B  erase     START  done      (or just type)",
		24, PaperUI.FAINT, HORIZONTAL_ALIGNMENT_CENTER))
	card.reset_size()
	card.size = card.get_combined_minimum_size()
	card.position = (Vector2(1920, 1080) - card.size) * 0.5
	_sfx = AudioStreamPlayer.new()
	_sfx.bus = "Effects"
	_sfx.stream = Synth.blip(720.0, 0.04, 0.3)
	add_child(_sfx)
	_refresh()


func _mono() -> Font:
	var f := SystemFont.new()
	f.font_names = PackedStringArray(["Consolas", "Courier New", "monospace"])
	f.font_weight = 700
	return f


func _refresh() -> void:
	for r in _cells.size():
		for c in _cells[r].size():
			PaperUI.set_card_color(_cells[r][c], PaperUI.HILITE if r == _row and c == _col else PaperUI.PAPER)
	var shown := text
	var cursor := "_" if fmod(_blink, 1.0) < 0.6 and text.length() < max_len else " "
	_name_label.text = (shown + cursor + "·".repeat(maxi(0, max_len - text.length() - 1))) if text.length() < max_len else shown


func _process(delta: float) -> void:
	_blink += delta * 1.6
	_refresh()


func _move_to(r: int, c: int) -> void:
	if r == _row and c == _col:
		return
	_row = r
	_col = clampi(c, 0, _cells[_row].size() - 1)
	_sfx.play()


func _move(dr: int, dc: int) -> void:
	var r := posmod(_row + dr, _cells.size())
	var c := _col
	if dr != 0:
		# keep the column roughly lined up between the letter rows and the wide bottom row
		if r == ROWS.size():
			c = clampi(_col * SPECIAL.size() / 10, 0, SPECIAL.size() - 1)
		elif _row == ROWS.size():
			c = clampi(_col * 10 / SPECIAL.size() + 1, 0, 9)
	else:
		c = posmod(_col + dc, _cells[r].size())
	_row = r
	_col = c
	_sfx.play()


func _press() -> void:
	if _row == ROWS.size():
		match SPECIAL[_col]:
			"SPACE":
				_type(" ")
			"DEL":
				_erase()
			"END":
				_finish()
		return
	_type(ROWS[_row][_col])


func _type(ch: String) -> void:
	if text.length() >= max_len:
		return
	if ch == " " and (text.is_empty() or text.ends_with(" ")):
		return
	text += ch
	_sfx.play()
	if text.length() >= max_len:
		# full: hop the cursor to END
		_row = ROWS.size()
		_col = SPECIAL.size() - 1


func _erase() -> void:
	if not text.is_empty():
		text = text.left(text.length() - 1)
		_sfx.play()


func _finish() -> void:
	var t := text.strip_edges()
	if t.is_empty():
		t = "HOP"
	finished.emit(t)
	queue_free()


func _cancel() -> void:
	cancelled.emit()
	queue_free()


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_pressed():
		return
	get_viewport().set_input_as_handled()
	# keyboard typing first
	if event is InputEventKey:
		var k := event as InputEventKey
		if k.keycode == KEY_ENTER or k.keycode == KEY_KP_ENTER:
			_finish()
			return
		if k.keycode == KEY_ESCAPE:
			_cancel()
			return
		if k.keycode == KEY_BACKSPACE:
			_erase()
			return
		var ch := String.chr(k.unicode).to_upper() if k.unicode > 0 else ""
		if not ch.is_empty() and (ch == " " or "".join(ROWS).contains(ch)):
			_type(ch)
			return
	if event.is_action_pressed("ui_up", true):
		_move(-1, 0)
	elif event.is_action_pressed("ui_down", true):
		_move(1, 0)
	elif event.is_action_pressed("ui_left", true):
		_move(0, -1)
	elif event.is_action_pressed("ui_right", true):
		_move(0, 1)
	elif event is InputEventJoypadButton and (event as InputEventJoypadButton).button_index == JOY_BUTTON_START:
		_finish()
	elif event.is_action_pressed("ui_accept"):
		_press()
	elif event.is_action_pressed("ui_cancel"):
		if text.is_empty():
			_cancel()
		else:
			_erase()
