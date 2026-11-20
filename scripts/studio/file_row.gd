class_name FileRow
extends HBoxContainer
## A file field: shows the chosen file name, with Browse, play (audio) and clear.

signal changed(path: String)

var path := ""
var kind := "audio"  # "audio" | "image"
var _edit: LineEdit


func _init(start_path := "", file_kind := "audio") -> void:
	path = start_path
	kind = file_kind
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_edit = LineEdit.new()
	_edit.editable = false
	_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_edit.placeholder_text = "(none)"
	add_child(_edit)
	add_child(StudioUI.button("Browse…", _browse))
	if kind == "audio":
		add_child(StudioUI.button("▶", func() -> void: Studio.instance.preview_audio(path), "Play / stop"))
	add_child(StudioUI.button("✕", func() -> void: set_path(""), "Clear"))
	_show()


func _browse() -> void:
	var filters := Studio.AUDIO_FILTER if kind == "audio" else Studio.IMAGE_FILTER
	Studio.instance.pick_file(filters, set_path)


func set_path(p: String) -> void:
	path = p
	_show()
	changed.emit(p)


func _show() -> void:
	_edit.text = path.get_file()
	_edit.tooltip_text = path
	var missing := not path.is_empty() and not FileAccess.file_exists(path)
	_edit.add_theme_color_override("font_uneditable_color", Color("ff6b6b") if missing else Color(1, 1, 1, 0.85))
	if missing:
		_edit.text += "   (missing!)"
