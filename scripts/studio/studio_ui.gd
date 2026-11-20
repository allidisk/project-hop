class_name StudioUI
extends RefCounted
## Small helpers for building Hop Studio's forms in code.


static func button(text: String, cb: Callable, tooltip := "") -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tooltip
	b.focus_mode = Control.FOCUS_NONE  # keep Space free for play/advance
	b.pressed.connect(cb)
	return b


static func label(text: String, font_size := 0, color := Color(0, 0, 0, 0)) -> Label:
	var l := Label.new()
	l.text = text
	if font_size > 0:
		l.add_theme_font_size_override("font_size", font_size)
	if color.a > 0.0:
		l.add_theme_color_override("font_color", color)
	return l


static func hint(text: String) -> Label:
	var l := label(text, 15, Color(1, 1, 1, 0.55))
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 200
	return l


static func header(text: String) -> Label:
	var l := label(text, 24, Color("ffd34f"))
	return l


static func spin(min_v: float, max_v: float, step: float, value: float, cb: Callable, suffix := "") -> SpinBox:
	var s := SpinBox.new()
	s.min_value = min_v
	s.max_value = max_v
	s.step = step
	s.value = value
	s.suffix = suffix
	s.custom_minimum_size.x = 130
	s.value_changed.connect(cb)
	return s


static func line(text: String, cb: Callable, placeholder := "") -> LineEdit:
	var e := LineEdit.new()
	e.text = text
	e.placeholder_text = placeholder
	e.text_changed.connect(cb)
	return e


## OptionButton over string items; cb receives the chosen string.
static func option(items: Array, selected: String, cb: Callable) -> OptionButton:
	var o := OptionButton.new()
	o.focus_mode = Control.FOCUS_NONE
	for i in items.size():
		o.add_item(str(items[i]))
		if str(items[i]) == selected:
			o.select(i)
	o.item_selected.connect(func(i: int) -> void: cb.call(o.get_item_text(i)))
	return o


static func color(c: Color, cb: Callable) -> ColorPickerButton:
	var b := ColorPickerButton.new()
	b.color = c
	b.edit_alpha = false
	b.custom_minimum_size = Vector2(90, 30)
	b.focus_mode = Control.FOCUS_NONE
	b.color_changed.connect(cb)
	return b


static func grid(parent: Control, cols := 2) -> GridContainer:
	var g := GridContainer.new()
	g.columns = cols
	g.add_theme_constant_override("h_separation", 14)
	g.add_theme_constant_override("v_separation", 8)
	g.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(g)
	return g


static func row(g: GridContainer, text: String, control: Control) -> Control:
	var l := label(text)
	l.custom_minimum_size.x = 170
	g.add_child(l)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	g.add_child(control)
	return control


static func hbox(parent: Control, controls: Array = []) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	for c: Control in controls:
		h.add_child(c)
	parent.add_child(h)
	return h


static func clear(node: Node) -> void:
	for c in node.get_children():
		node.remove_child(c)
		c.queue_free()


static func hex(c: Color) -> String:
	return "#" + c.to_html(false)
